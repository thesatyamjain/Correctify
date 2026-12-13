package com.correctify.app.correctify

import android.content.Context
import com.google.mediapipe.tasks.genai.llminference.LlmInference
import java.io.File

/**
 * Process-wide singleton holding the MediaPipe LlmInference instance so MainActivity
 * and CorrectifyAccessibilityService share memory without loading Gemma 2B twice.
 */
object LlmEngineHolder {
    private const val MODEL_FILE_NAME = "qwen2.5-0.5b-instruct.task"
    private const val MIN_MODEL_BYTES = 100L * 1024L * 1024L

    @Volatile
    private var llmInference: LlmInference? = null

    @Volatile
    private var currentModelPath: String? = null

    private val lock = Any()

    fun isLoaded(): Boolean = llmInference != null

    fun init(context: Context, modelPath: String): Boolean {
        val file = File(modelPath)
        if (!file.exists()) {
            throw IllegalArgumentException("Model file does not exist at $modelPath")
        }
        synchronized(lock) {
            if (llmInference != null && currentModelPath == modelPath) {
                return true
            }
            val options = LlmInference.LlmInferenceOptions.builder()
                .setModelPath(modelPath)
                .setMaxTokens(512)
                .build()
            llmInference = LlmInference.createFromOptions(context.applicationContext, options)
            currentModelPath = modelPath
            return true
        }
    }

    fun generate(prompt: String): String {
        val engine = llmInference ?: throw IllegalStateException("MediaPipe LLM is not initialized")
        return engine.generateResponse(prompt)
    }

    fun release() {
        synchronized(lock) {
            llmInference = null
            currentModelPath = null
        }
    }

    /**
     * Proofreads text using on-device Gemma if downloaded, or instant offline rules.
     */
    fun proofreadForOverlay(context: Context, rawText: String): String {
        val cleanInput = rawText.trim()
        if (cleanInput.isEmpty()) return rawText

        ensureModelIfDownloaded(context)

        val engine = llmInference
        if (engine != null) {
            try {
                val prompt = buildGrammarPrompt(cleanInput)
                val out = sanitizeModelOutput(engine.generateResponse(prompt))
                if (out.isNotEmpty()) return out
            } catch (_: Exception) {
                // Fall through to instant heuristic engine
            }
        }
        return heuristicProofread(cleanInput)
    }

    private fun ensureModelIfDownloaded(context: Context) {
        if (llmInference != null) return
        val appFlutterDir = File(context.applicationContext.filesDir.parentFile, "app_flutter/models/$MODEL_FILE_NAME")
        if (appFlutterDir.exists() && appFlutterDir.length() > MIN_MODEL_BYTES) {
            try {
                init(context, appFlutterDir.absolutePath)
            } catch (_: Exception) {
                // Ignore and fall back to heuristic rules
            }
        }
    }

    private fun buildGrammarPrompt(input: String): String {
        return "<|im_start|>user\n" +
            "You are an expert writing and proofreading assistant. Fix all grammatical mistakes, spelling errors, and punctuation. Maintain original meaning.\n" +
            "Output strictly the corrected text. Do NOT add preamble, quotes, explanations, or notes.\n\n" +
            "Text:\n\"\"\"\n$input\n\"\"\"<|im_end|>\n" +
            "<|im_start|>assistant\n"
    }

    private fun sanitizeModelOutput(raw: String): String {
        var out = raw.replace("<|im_end|>", "").replace("<|endoftext|>", "").trim()
        if (out.length >= 2 && ((out.startsWith("\"") && out.endsWith("\"")) || (out.startsWith("'") && out.endsWith("'")))) {
            out = out.substring(1, out.length - 1).trim()
        }
        val preambles = listOf(
            Regex("^Here is the corrected (version|text):\\s*", RegexOption.IGNORE_CASE),
            Regex("^Corrected text:\\s*", RegexOption.IGNORE_CASE),
            Regex("^Correction:\\s*", RegexOption.IGNORE_CASE)
        )
        for (r in preambles) {
            out = out.replaceFirst(r, "")
        }
        return out.trim()
    }

    private fun heuristicProofread(input: String): String {
        var text = input
        val rules = listOf(
            Regex("\\b(their|there)\\s+(going to|able to|planning to)\\b", RegexOption.IGNORE_CASE) to "they're $2",
            Regex("\\b(your)\\s+(welcome|right|wrong|mistaken|correct)\\b", RegexOption.IGNORE_CASE) to "you're $2",
            Regex("\\bcould\\s+of\\b", RegexOption.IGNORE_CASE) to "could have",
            Regex("\\bwould\\s+of\\b", RegexOption.IGNORE_CASE) to "would have",
            Regex("\\bshould\\s+of\\b", RegexOption.IGNORE_CASE) to "should have",
            Regex("\\balot\\b", RegexOption.IGNORE_CASE) to "a lot",
            Regex("\\bdefinately\\b", RegexOption.IGNORE_CASE) to "definitely",
            Regex("\\bseperate\\b", RegexOption.IGNORE_CASE) to "separate",
            Regex("\\boccured\\b", RegexOption.IGNORE_CASE) to "occurred",
            Regex("\\buntill\\b", RegexOption.IGNORE_CASE) to "until",
            Regex("\\baccomodate\\b", RegexOption.IGNORE_CASE) to "accommodate",
            Regex("\\brecieve\\b", RegexOption.IGNORE_CASE) to "receive",
            Regex("\\bacheive\\b", RegexOption.IGNORE_CASE) to "achieve",
            Regex("\\bloose\\s+(the|a|an|my|your|his|her|their|our|control|focus|hope)\\b", RegexOption.IGNORE_CASE) to "lose $1",
            Regex("\\bto\\s+much\\b", RegexOption.IGNORE_CASE) to "too much",
            Regex("\\bto\\s+many\\b", RegexOption.IGNORE_CASE) to "too many",
            Regex("\\bi\\b") to "I",
            Regex("\\bi'm\\b", RegexOption.IGNORE_CASE) to "I'm",
            Regex("\\bdont\\b", RegexOption.IGNORE_CASE) to "don't",
            Regex("\\bcant\\b", RegexOption.IGNORE_CASE) to "can't",
            Regex("\\bwont\\b", RegexOption.IGNORE_CASE) to "won't",
            Regex("\\bdidnt\\b", RegexOption.IGNORE_CASE) to "didn't"
        )
        for ((pattern, replacement) in rules) {
            text = pattern.replace(text, replacement)
        }
        text = text.replace(Regex("[ \\t]{2,}"), " ").trim()
        if (text.isNotEmpty() && text[0].isLowerCase()) {
            text = text[0].uppercaseChar() + text.substring(1)
        }
        if (text.isNotEmpty() && !text.last().let { it == '.' || it == '!' || it == '?' }) {
            text = "$text."
        }
        return text
    }
}
