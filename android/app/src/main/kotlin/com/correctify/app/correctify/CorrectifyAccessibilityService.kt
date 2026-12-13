package com.correctify.app.correctify

import android.accessibilityservice.AccessibilityService
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.LinearLayout
import android.widget.TextView
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlin.math.abs

class CorrectifyAccessibilityService : AccessibilityService() {

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var windowManager: WindowManager? = null
    private var pillContainer: LinearLayout? = null
    private var pillLabel: TextView? = null
    private var dotView: View? = null
    private var layoutParams: WindowManager.LayoutParams? = null

    private var activeNode: AccessibilityNodeInfo? = null
    private var activeTone: OverlayTone = OverlayTone.GRAMMAR
    private var isProcessing = false
    private var hideJob: Job? = null
    private var scanJob: Job? = null

    override fun onServiceConnected() {
        super.onServiceConnected()
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        if (event == null) return
        val pkg = event.packageName?.toString()
        if (pkg == applicationContext.packageName) {
            hidePill()
            return
        }

        when (event.eventType) {
            AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED,
            AccessibilityEvent.TYPE_VIEW_FOCUSED -> {
                val source = event.source ?: rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
                if (source == null || !source.isEditable || source.isPassword) {
                    if (event.eventType == AccessibilityEvent.TYPE_VIEW_FOCUSED) {
                        hidePill()
                    }
                    return
                }

                val currentText = source.text?.toString()?.trim() ?: ""
                if (currentText.length >= 4) {
                    activeNode = source
                    showOrUpdatePill()
                    scheduleLiveScan(currentText)
                } else {
                    hidePill()
                }
            }

            AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED -> {
                val focused = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)
                if (focused == null || !focused.isEditable || focused.isPassword) {
                    hidePill()
                }
            }
        }
    }

    override fun onInterrupt() {
        hidePill()
    }

    override fun onDestroy() {
        super.onDestroy()
        hidePill()
        serviceScope.cancel()
    }

    private fun dp(value: Int): Int {
        return TypedValue.applyDimension(
            TypedValue.COMPLEX_UNIT_DIP,
            value.toFloat(),
            resources.displayMetrics
        ).toInt()
    }

    private fun scheduleLiveScan(text: String) {
        if (isProcessing) return
        scanJob?.cancel()
        scanJob = serviceScope.launch {
            delay(280)
            val count = withContext(Dispatchers.Default) {
                LlmEngineHolder.countHeuristicFixes(text, activeTone)
            }
            updateBadgeState(count)
        }
    }

    private fun updateBadgeState(issueCount: Int) {
        if (isProcessing) return
        val label = pillLabel ?: return
        val dotBg = dotView?.background as? GradientDrawable
        if (issueCount > 0) {
            label.text = if (issueCount == 1) "1 fix" else "$issueCount fixes"
            dotBg?.setColor(Color.parseColor("#EF4444"))
        } else {
            label.text = activeTone.label
            dotBg?.setColor(Color.parseColor("#10B981"))
        }
    }

    private fun showOrUpdatePill() {
        hideJob?.cancel()
        if (pillContainer == null) {
            createPillView()
        }
        if (pillContainer?.visibility != View.VISIBLE) {
            pillContainer?.visibility = View.VISIBLE
        }
    }

    private fun hidePill() {
        hideJob?.cancel()
        scanJob?.cancel()
        val container = pillContainer ?: return
        if (container.windowToken != null) {
            try {
                windowManager?.removeView(container)
            } catch (_: Exception) {
            }
        }
        pillContainer = null
        pillLabel = null
        dotView = null
        activeNode = null
    }

    private fun createPillView() {
        val wm = windowManager ?: return

        val bg = GradientDrawable().apply {
            setColor(Color.parseColor("#13161C"))
            cornerRadius = dp(20).toFloat()
            setStroke(dp(1), Color.parseColor("#262C38"))
        }

        val dotBg = GradientDrawable().apply {
            shape = GradientDrawable.OVAL
            setColor(Color.parseColor("#10B981"))
        }

        val dot = View(this).apply {
            background = dotBg
            layoutParams = LinearLayout.LayoutParams(dp(8), dp(8)).apply {
                marginEnd = dp(8)
            }
        }
        dotView = dot

        val label = TextView(this).apply {
            text = activeTone.label
            setTextColor(Color.parseColor("#F3F4F6"))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 12f)
            typeface = android.graphics.Typeface.DEFAULT_BOLD
        }
        pillLabel = label

        val container = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
            background = bg
            elevation = dp(6).toFloat()
            setPadding(dp(12), dp(8), dp(14), dp(8))
            addView(dot)
            addView(label)
        }

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.END
            x = dp(16)
            y = dp(220)
        }
        layoutParams = params

        var initialX = 0
        var initialY = 0
        var initialTouchX = 0f
        var initialTouchY = 0f
        var moved = false
        var downTime = 0L

        container.setOnTouchListener { _, event ->
            when (event.action) {
                MotionEvent.ACTION_DOWN -> {
                    initialX = params.x
                    initialY = params.y
                    initialTouchX = event.rawX
                    initialTouchY = event.rawY
                    moved = false
                    downTime = System.currentTimeMillis()
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = (initialTouchX - event.rawX).toInt()
                    val dy = (event.rawY - initialTouchY).toInt()
                    if (abs(dx) > dp(4) || abs(dy) > dp(4)) {
                        moved = true
                        params.x = (initialX + dx).coerceAtLeast(0)
                        params.y = (initialY + dy).coerceAtLeast(dp(48))
                        try {
                            wm.updateViewLayout(container, params)
                        } catch (_: Exception) {
                        }
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved) {
                        val elapsed = System.currentTimeMillis() - downTime
                        if (elapsed >= ViewConfiguration.getLongPressTimeout()) {
                            cycleTone()
                        } else {
                            triggerFix()
                        }
                    }
                    true
                }
                else -> false
            }
        }

        try {
            wm.addView(container, params)
            pillContainer = container
        } catch (_: Exception) {
            pillContainer = null
        }
    }

    private fun cycleTone() {
        val values = OverlayTone.values()
        activeTone = values[(activeTone.ordinal + 1) % values.size]
        pillLabel?.text = activeTone.label
        val node = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: activeNode
        val text = node?.text?.toString() ?: ""
        if (text.trim().length >= 4) {
            scheduleLiveScan(text)
        }
    }

    private fun triggerFix() {
        if (isProcessing) return
        val node = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT) ?: activeNode
        if (node == null || !node.isEditable || node.isPassword) {
            hidePill()
            return
        }

        val currentText = node.text?.toString() ?: ""
        if (currentText.trim().length < 2) return

        isProcessing = true
        pillLabel?.text = "Polishing..."

        serviceScope.launch {
            val corrected = withContext(Dispatchers.Default) {
                LlmEngineHolder.proofreadForOverlay(applicationContext, currentText, activeTone)
            }

            if (corrected != currentText) {
                val args = Bundle().apply {
                    putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, corrected)
                }
                node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)
                pillLabel?.text = "Fixed"
                (dotView?.background as? GradientDrawable)?.setColor(Color.parseColor("#10B981"))
            } else {
                pillLabel?.text = "Clean"
                (dotView?.background as? GradientDrawable)?.setColor(Color.parseColor("#10B981"))
            }

            isProcessing = false
            hideJob?.cancel()
            hideJob = serviceScope.launch {
                delay(1600)
                val latest = rootInActiveWindow?.findFocus(AccessibilityNodeInfo.FOCUS_INPUT)?.text?.toString() ?: ""
                if (latest.trim().length >= 4) {
                    scheduleLiveScan(latest)
                } else {
                    pillLabel?.text = activeTone.label
                }
            }
        }
    }
}
