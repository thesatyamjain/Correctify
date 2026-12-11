package com.correctify.app.correctify

import android.app.Activity
import android.content.ComponentName
import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.correctify.app/llm"
    private val scope = CoroutineScope(Dispatchers.Main)

    private var incomingText: String? = null
    private var isReadOnly: Boolean = false
    private var intentAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent == null) return
        intentAction = intent.action

        when (intent.action) {
            Intent.ACTION_PROCESS_TEXT -> {
                incomingText = intent.getCharSequenceExtra(Intent.EXTRA_PROCESS_TEXT)?.toString()
                isReadOnly = intent.getBooleanExtra(Intent.EXTRA_PROCESS_TEXT_READONLY, false)
            }
            Intent.ACTION_SEND -> {
                if (intent.type?.startsWith("text/") == true) {
                    incomingText = intent.getStringExtra(Intent.EXTRA_TEXT)
                    isReadOnly = true
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getIncomingText" -> {
                    val data = mapOf(
                        "text" to incomingText,
                        "isReadOnly" to isReadOnly,
                        "action" to intentAction
                    )
                    // Reset single-use incoming text once fetched
                    incomingText = null
                    result.success(data)
                }

                "finishWithReplacement" -> {
                    val replacement = call.argument<String>("text") ?: ""
                    if (intentAction == Intent.ACTION_PROCESS_TEXT && !isReadOnly) {
                        val returnIntent = Intent().apply {
                            putExtra(Intent.EXTRA_PROCESS_TEXT, replacement)
                        }
                        setResult(Activity.RESULT_OK, returnIntent)
                    }
                    finish()
                    result.success(true)
                }

                "initModel" -> {
                    val modelPath = call.argument<String>("modelPath")
                    if (modelPath.isNullOrBlank()) {
                        result.error("INVALID_PATH", "Model path is null or empty", null)
                        return@setMethodCallHandler
                    }

                    val file = File(modelPath)
                    if (!file.exists()) {
                        result.error("FILE_NOT_FOUND", "Model file does not exist at $modelPath", null)
                        return@setMethodCallHandler
                    }

                    scope.launch {
                        try {
                            withContext(Dispatchers.Default) {
                                LlmEngineHolder.init(applicationContext, modelPath)
                            }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("INIT_FAILED", e.localizedMessage ?: "Unknown initialization error", null)
                        }
                    }
                }

                "isModelLoaded" -> {
                    result.success(LlmEngineHolder.isLoaded())
                }

                "releaseModel" -> {
                    LlmEngineHolder.release()
                    result.success(true)
                }

                "generate" -> {
                    val prompt = call.argument<String>("prompt")
                    if (prompt.isNullOrBlank()) {
                        result.error("EMPTY_PROMPT", "Prompt cannot be empty", null)
                        return@setMethodCallHandler
                    }

                    if (!LlmEngineHolder.isLoaded()) {
                        result.error("NOT_INITIALIZED", "MediaPipe LLM is not initialized", null)
                        return@setMethodCallHandler
                    }

                    scope.launch {
                        try {
                            val output = withContext(Dispatchers.Default) {
                                LlmEngineHolder.generate(prompt)
                            }
                            result.success(output)
                        } catch (e: Exception) {
                            result.error("INFERENCE_ERROR", e.localizedMessage ?: "Inference failed", null)
                        }
                    }
                }

                "isAccessibilityEnabled" -> {
                    result.success(isAccessibilityServiceEnabled())
                }

                "openAccessibilitySettings" -> {
                    val intent = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    startActivity(intent)
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun isAccessibilityServiceEnabled(): Boolean {
        val expected = ComponentName(this, CorrectifyAccessibilityService::class.java).flattenToString()
        val enabled = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        return enabled.split(':').any { it.equals(expected, ignoreCase = true) }
    }
}
