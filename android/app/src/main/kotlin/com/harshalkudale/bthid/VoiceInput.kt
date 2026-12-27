package com.harshalkudale.bthid

import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.EventChannel

/**
 * Speech to text on the phone with Android's own recognizer. The Flutter side
 * decides what to type; this only listens and reports words.
 *
 * Every call must be on the main thread, as [SpeechRecognizer] requires.
 * Events go to [sink] as maps with a "type" of ready, begin, level, partial,
 * final, error or end.
 */
object VoiceInput : RecognitionListener {
    private var recognizer: SpeechRecognizer? = null
    var sink: EventChannel.EventSink? = null
    var listening = false
        private set

    fun available(context: Context): Boolean = SpeechRecognizer.isRecognitionAvailable(context)

    /** [language] is a BCP 47 tag such as en-IN, or empty for the phone's language. */
    fun start(context: Context, language: String): Boolean {
        if (!available(context)) {
            emit("error", "code" to -1, "message" to "This phone has no speech recognition service. Turn on Google's speech services or install one.")
            return false
        }
        cancel(notify = false)
        val r = SpeechRecognizer.createSpeechRecognizer(context.applicationContext)
        recognizer = r
        r.setRecognitionListener(this)
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
            .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
            .putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            .putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, context.packageName)
        if (language.isNotBlank()) {
            intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
            intent.putExtra(RecognizerIntent.EXTRA_LANGUAGE_PREFERENCE, language)
        }
        if (android.os.Build.VERSION.SDK_INT >= 33) {
            // Ask for punctuation and capitals where the recognizer supports it.
            intent.putExtra(RecognizerIntent.EXTRA_ENABLE_FORMATTING, RecognizerIntent.FORMATTING_OPTIMIZE_QUALITY)
        }
        listening = true
        return try {
            r.startListening(intent)
            true
        } catch (e: Exception) {
            listening = false
            emit("error", "code" to -2, "message" to (e.message ?: "Couldn't start listening"))
            false
        }
    }

    /** Stop listening and deliver what was heard so far. */
    fun stop() {
        recognizer?.stopListening()
    }

    /** Stop listening and throw away anything not yet delivered. */
    fun cancel(notify: Boolean = true) {
        val r = recognizer ?: return
        recognizer = null
        listening = false
        runCatching { r.cancel() }
        runCatching { r.destroy() }
        if (notify) emit("end")
    }

    private fun finish() {
        val r = recognizer
        recognizer = null
        listening = false
        if (r != null) runCatching { r.destroy() }
        emit("end")
    }

    private fun emit(type: String, vararg extra: Pair<String, Any?>) {
        sink?.success(mapOf("type" to type) + extra)
    }

    private fun first(results: Bundle?): String =
        results?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull() ?: ""

    override fun onReadyForSpeech(params: Bundle?) = emit("ready")
    override fun onBeginningOfSpeech() = emit("begin")
    override fun onRmsChanged(rmsdB: Float) = emit("level", "db" to rmsdB.toDouble())
    override fun onBufferReceived(buffer: ByteArray?) {}
    override fun onEndOfSpeech() {}
    override fun onPartialResults(partialResults: Bundle?) = emit("partial", "text" to first(partialResults))
    override fun onEvent(eventType: Int, params: Bundle?) {}

    override fun onResults(results: Bundle?) {
        emit("final", "text" to first(results))
        finish()
    }

    override fun onError(error: Int) {
        emit("error", "code" to error, "message" to describe(error))
        finish()
    }

    fun describe(error: Int): String = when (error) {
        SpeechRecognizer.ERROR_NO_MATCH -> "Didn't catch that."
        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "Didn't hear anything."
        SpeechRecognizer.ERROR_AUDIO -> "The microphone isn't available."
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "Microphone permission is off."
        SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT,
        SpeechRecognizer.ERROR_SERVER, SpeechRecognizer.ERROR_SERVER_DISCONNECTED ->
            "Speech recognition needs a connection, or the offline language pack."
        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED, SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE ->
            "That language isn't available. Pick another one or download it in the phone's voice settings."
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "The recognizer is busy. Try again."
        SpeechRecognizer.ERROR_TOO_MANY_REQUESTS -> "Too many requests. Wait a moment and try again."
        else -> "Speech recognition stopped (error $error)."
    }
}
