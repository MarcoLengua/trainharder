package com.trainharder.trainharder

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import io.flutter.plugin.common.EventChannel
import org.json.JSONArray
import org.json.JSONObject
import org.vosk.LibVosk
import org.vosk.LogLevel
import org.vosk.Model
import org.vosk.Recognizer
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import java.util.zip.ZipInputStream
import kotlin.math.log10
import kotlin.math.sqrt
import kotlin.math.tanh

/**
 * Offline, always-on "start" / "stop" detection with Vosk.
 *
 * Unlike Android's SpeechRecognizer (built for dictation, short sessions, no gain control),
 * this reads the raw microphone continuously, applies an adjustable gain, and runs a
 * grammar-restricted recognizer that only has to choose between a handful of words.
 * That makes it far more reliable when the phone is a few metres away.
 */
class KeywordSpotter(private val context: Context) {

    private data class Lang(
        val modelName: String,
        val start: Set<String>,
        val stop: Set<String>,
        /** Other words the recognizer may pick instead of a command: the app's own
         *  announcements and common filler. They soak up speech that is not a command. */
        val distractors: List<String>,
    )

    private val languages = mapOf(
        "en" to Lang(
            "vosk-model-small-en-us-0.15",
            start = setOf("start"),
            stop = setOf("stop"),
            distractors = listOf(
                "go", "time", "done", "second", "seconds", "minute", "minutes", "plus",
                "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                "ready", "cancelled", "ok", "yes", "no", "hey", "come", "on", "and", "the",
            ),
        ),
        "de" to Lang(
            "vosk-model-small-de-0.15",
            start = setOf("start", "starten", "los"),
            stop = setOf("stopp", "stop", "halt"),
            distractors = listOf(
                "zeit", "fertig", "sekunde", "sekunden", "minute", "minuten", "plus",
                "eins", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun", "zehn",
                "bereit", "abgebrochen", "ja", "nein", "okay", "und", "noch", "komm",
            ),
        ),
    )

    @Volatile var sink: EventChannel.EventSink? = null
    @Volatile var gain: Float = 5f

    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private val session = AtomicInteger(0)

    private var model: Model? = null
    private var modelName: String? = null

    init {
        LibVosk.setLogLevel(LogLevel.WARNINGS)
    }

    fun start(languageCode: String, gain: Float) {
        this.gain = gain
        val lang = languages[languageCode] ?: languages.getValue("en")
        val token = session.incrementAndGet() // ends any running loop
        worker.execute {
            try {
                val m = loadModel(lang) ?: return@execute
                if (token == session.get()) listen(m, lang, token)
            } catch (e: Throwable) {
                emit("error", "message" to (e.message ?: e.toString()))
            }
        }
    }

    fun stop() {
        session.incrementAndGet()
    }

    fun release() {
        stop()
        worker.execute {
            model?.close()
            model = null
        }
        worker.shutdown()
    }

    // ---------------------------------------------------------------- model

    private fun loadModel(lang: Lang): Model? {
        if (modelName == lang.modelName && model != null) return model
        val root = File(context.filesDir, "vosk")
        val dir = File(root, lang.modelName)
        val ready = File(dir, ".ready")
        if (!ready.exists()) {
            emit("model", "state" to "downloading", "progress" to 0.0)
            val zip = File(context.cacheDir, "${lang.modelName}.zip")
            try {
                download("https://alphacephei.com/vosk/models/${lang.modelName}.zip", zip)
                emit("model", "state" to "unpacking")
                dir.deleteRecursively()
                unzip(zip, root)
                ready.createNewFile()
            } catch (e: Throwable) {
                emit("model", "state" to "error", "message" to (e.message ?: e.toString()))
                return null
            } finally {
                zip.delete()
            }
        }
        emit("model", "state" to "loading")
        model?.close()
        model = Model(dir.absolutePath)
        modelName = lang.modelName
        emit("model", "state" to "ready")
        return model
    }

    private fun download(url: String, target: File) {
        val conn = URL(url).openConnection() as HttpURLConnection
        conn.connectTimeout = 15000
        conn.readTimeout = 30000
        conn.connect()
        if (conn.responseCode != 200) throw IllegalStateException("HTTP ${conn.responseCode}")
        val total = conn.contentLengthLong
        var done = 0L
        var lastReport = 0L
        conn.inputStream.use { input ->
            FileOutputStream(target).use { out ->
                val buf = ByteArray(64 * 1024)
                while (true) {
                    val n = input.read(buf)
                    if (n < 0) break
                    out.write(buf, 0, n)
                    done += n
                    val now = SystemClock.elapsedRealtime()
                    if (total > 0 && now - lastReport > 250) {
                        lastReport = now
                        emit("model", "state" to "downloading", "progress" to done.toDouble() / total)
                    }
                }
            }
        }
    }

    private fun unzip(zip: File, into: File) {
        val base = into.canonicalPath + File.separator
        ZipInputStream(zip.inputStream().buffered()).use { zis ->
            while (true) {
                val entry = zis.nextEntry ?: break
                val out = File(into, entry.name)
                if (!out.canonicalPath.startsWith(base)) throw SecurityException("Bad zip entry")
                if (entry.isDirectory) {
                    out.mkdirs()
                } else {
                    out.parentFile?.mkdirs()
                    FileOutputStream(out).use { zis.copyTo(it) }
                }
            }
        }
    }

    // ---------------------------------------------------------------- audio

    @SuppressLint("MissingPermission") // checked in MainActivity before start()
    private fun listen(model: Model, lang: Lang, token: Int) {
        val rate = 16000
        val chunk = 800 // 50 ms
        val minBuf = AudioRecord.getMinBufferSize(
            rate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT
        )
        val record = AudioRecord(
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            rate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
            maxOf(minBuf, rate) // 1 s ring buffer
        )
        if (record.state != AudioRecord.STATE_INITIALIZED) {
            record.release()
            emit("error", "message" to "Microphone could not be opened")
            return
        }

        val vocab = JSONArray()
        (lang.start + lang.stop + lang.distractors).forEach { vocab.put(it) }
        vocab.put("[unk]")
        val recognizer = Recognizer(model, rate.toFloat(), vocab.toString())
        recognizer.setWords(true)
        recognizer.setEndpointerMode(Recognizer.EndpointerMode.SHORT)

        val buf = ShortArray(chunk)
        var lastLevelAt = 0L
        var candidate: String? = null
        var candidateHits = 0
        var lastHeard = ""

        record.startRecording()
        emit("state", "listening" to true)
        try {
            while (token == session.get()) {
                val n = record.read(buf, 0, chunk)
                if (n <= 0) continue

                // Gain with a soft limiter, so loud speech close by is not clipped harshly.
                val g = gain
                var sumSq = 0.0
                for (i in 0 until n) {
                    val x = buf[i] / 32768f * g
                    val y = if (g <= 1f) x else tanh(x)
                    buf[i] = (y * 32767f).toInt().toShort()
                    sumSq += (y * y).toDouble()
                }
                val now = SystemClock.elapsedRealtime()
                if (now - lastLevelAt > 100) {
                    lastLevelAt = now
                    val rms = sqrt(sumSq / n)
                    emit("level", "db" to (20 * log10(rms.coerceAtLeast(1e-5))))
                }

                val isFinal = recognizer.acceptWaveForm(buf, n)
                val text = if (isFinal) {
                    JSONObject(recognizer.result).optString("text")
                } else {
                    JSONObject(recognizer.partialResult).optString("partial")
                }
                val words = text.split(' ').filter { it.isNotBlank() && it != "[unk]" }
                val heard = words.takeLast(3).joinToString(" ")
                if (heard.isNotEmpty() && heard != lastHeard) {
                    lastHeard = heard
                    emit("heard", "text" to heard)
                }
                if (isFinal) lastHeard = ""

                val cmd = words.lastOrNull()?.let {
                    when (it) {
                        in lang.start -> "start"
                        in lang.stop -> "stop"
                        else -> null
                    }
                }
                if (cmd == null) {
                    candidate = null
                    candidateHits = 0
                    continue
                }
                // Partial results can flicker on noise: require the command in two
                // consecutive updates (~100 ms) unless the utterance is already final.
                candidateHits = if (cmd == candidate) candidateHits + 1 else 1
                candidate = cmd
                if (isFinal || candidateHits >= 2) {
                    emit("command", "command" to cmd)
                    recognizer.reset()
                    candidate = null
                    candidateHits = 0
                }
            }
        } finally {
            record.stop()
            record.release()
            recognizer.close()
            emit("state", "listening" to false)
        }
    }

    private fun emit(type: String, vararg fields: Pair<String, Any>) {
        val event = HashMap<String, Any>()
        event["type"] = type
        fields.forEach { (k, v) -> event[k] = v }
        main.post { sink?.success(event) }
    }
}
