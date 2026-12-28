package com.example.my_finance

import android.inputmethodservice.InputMethodService
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputConnection
import android.widget.Button
import android.widget.LinearLayout

/** System-wide Saraiki keyboard with exactly five additional Saraiki letters. */
class SaraikiKeyboardService : InputMethodService() {
    private enum class Layout { URDU, SARAIKI, ENGLISH }
    private var currentLayout = Layout.SARAIKI
    private var englishShift = false
    private val backgroundColor = Color.rgb(226, 231, 237)
    private val keyColor = Color.WHITE
    private val accentColor = Color.rgb(21, 101, 92)
    private val textColor = Color.rgb(28, 36, 44)
    private val saraikiTypeface by lazy { runCatching { Typeface.createFromAsset(assets, "flutter_assets/assets/fonts/languages/saraiki/Saraiki.ttf") }.getOrDefault(Typeface.DEFAULT) }

    override fun onCreateInputView(): View = buildKeyboard()

    private fun buildKeyboard(): View {
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(5), dp(6), dp(5), dp(8))
            setBackgroundColor(backgroundColor)
        }
        val toolbar = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
        addToolbarButton(toolbar, "اردو", Layout.URDU)
        addToolbarButton(toolbar, "Saraiki", Layout.SARAIKI)
        addToolbarButton(toolbar, "English", Layout.ENGLISH)
        root.addView(toolbar, LinearLayout.LayoutParams(-1, dp(42)))
        if (currentLayout == Layout.ENGLISH) {
            addEnglishRows(root)
        } else {
            if (currentLayout == Layout.SARAIKI) {
                addRow(root, listOf("ٻ", "ڄ", "ݙ", "ڳ", "ݨ"), rtl = true, keyHeight = 48)
            }
            addRow(root, listOf("ق", "و", "ع", "ر", "ت", "ٹ", "ث", "ص", "ض", "ط", "ظ"), rtl = true)
            addRow(root, listOf("ا", "س", "د", "ڈ", "ذ", "ف", "غ", "گ", "ح", "خ", "ج"), rtl = true)
            addRow(root, listOf("ز", "ژ", "ش", "چ", "ب", "پ", "ک", "ل", "م", "ن", "ں"), rtl = true)
            addRow(root, listOf("ء", "ی", "ے", "ئ", "ہ", "ھ", "ڑ", "آ", "ؤ", "⌫"), rtl = true)
            addBottomRow(root, rtl = true)
        }
        return root
    }

    private fun addToolbarButton(parent: LinearLayout, label: String, layout: Layout) {
        val selected = currentLayout == layout
        val button = Button(this).apply {
            text = label
            isAllCaps = false
            textSize = 13f
            setTextColor(if (selected) Color.WHITE else textColor)
            background = rounded(if (selected) accentColor else keyColor, 9)
            setPadding(dp(8), 0, dp(8), 0)
            setOnClickListener { currentLayout = layout; englishShift = false; refresh() }
        }
        parent.addView(button, LinearLayout.LayoutParams(0, dp(36), 1f).apply { setMargins(dp(3), 0, dp(3), 0) })
    }

    private fun addRow(parent: LinearLayout, keys: List<String>, rtl: Boolean, keyHeight: Int = 46) {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutDirection = if (rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
        }
        keys.forEach { key ->
            row.addView(makeKey(key, key == "⇧" || key == "⌫"),
                LinearLayout.LayoutParams(0, dp(keyHeight), 1f).apply { setMargins(dp(2), dp(3), dp(2), dp(3)) })
        }
        parent.addView(row, LinearLayout.LayoutParams(-1, dp(keyHeight + 6)))
    }

    private fun addBottomRow(parent: LinearLayout, rtl: Boolean) {
        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            layoutDirection = if (rtl) View.LAYOUT_DIRECTION_RTL else View.LAYOUT_DIRECTION_LTR
        }
        addSpecialKey(row, "؟", 1f) { commit("؟") }
        addSpecialKey(row, "،", 1f) { commit("،") }
        addSpecialKey(row, "English", 1.4f) { currentLayout = Layout.ENGLISH; refresh() }
        addSpecialKey(row, "خالی جگہ", 4f) { commit(" ") }
        addSpecialKey(row, "۔", 1f) { commit("۔") }
        addSpecialKey(row, "↵", 1.2f) { handleEnter() }
        parent.addView(row, LinearLayout.LayoutParams(-1, dp(49)))
    }

    private fun addEnglishRows(parent: LinearLayout) {
        val first = if (englishShift) "QWERTYUIOP" else "qwertyuiop"
        val second = if (englishShift) "ASDFGHJKL" else "asdfghjkl"
        val third = if (englishShift) "ZXCVBNM" else "zxcvbnm"
        addRow(parent, first.map { it.toString() }, rtl = false)
        addRow(parent, second.map { it.toString() }, rtl = false)
        val row = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
        addSpecialKey(row, "⇧", 1.2f) { englishShift = !englishShift; refresh() }
        third.forEach { char -> addSpecialKey(row, char.toString(), 1f) { commit(char.toString()) } }
        addSpecialKey(row, "⌫", 1.2f) { deleteOne() }
        parent.addView(row, LinearLayout.LayoutParams(-1, dp(49)))
        val bottom = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER }
        addSpecialKey(bottom, "?123", 1.3f) { commit("?") }
        addSpecialKey(bottom, ",", 1f) { commit(",") }
        addSpecialKey(bottom, "اردو", 1.4f) { currentLayout = Layout.URDU; refresh() }
        addSpecialKey(bottom, "space", 4f) { commit(" ") }
        addSpecialKey(bottom, ".", 1f) { commit(".") }
        addSpecialKey(bottom, "↵", 1.2f) { handleEnter() }
        parent.addView(bottom, LinearLayout.LayoutParams(-1, dp(49)))
    }

    private fun makeKey(label: String, special: Boolean = false): Button = Button(this).apply {
        text = label
        isAllCaps = false
        textSize = if (label.length == 1 && label[0].code > 127) 21f else 16f
        typeface = if (label.length == 1 && label[0].code in 0x0600..0x08FF) saraikiTypeface else Typeface.DEFAULT
        setTextColor(if (special) accentColor else textColor)
        background = rounded(keyColor, 7)
        minWidth = 0
        minimumWidth = 0
        setPadding(0, 0, 0, 0)
        setOnClickListener {
            when (label) {
                "⌫" -> deleteOne()
                "⇧" -> { englishShift = !englishShift; refresh() }
                else -> commit(label)
            }
        }
    }

    private fun addSpecialKey(parent: LinearLayout, label: String, weight: Float, action: () -> Unit) {
        val button = makeKey(label, true).apply {
            textSize = if (label == "space" || label == "خالی جگہ") 11f else 16f
            setOnClickListener { action() }
        }
        parent.addView(button, LinearLayout.LayoutParams(0, dp(43), weight).apply { setMargins(dp(2), dp(3), dp(2), dp(3)) })
    }

    private fun rounded(color: Int, radius: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }

    private fun commit(value: String) {
        currentInputConnection?.commitText(value, 1)
        if (currentLayout == Layout.ENGLISH && englishShift) { englishShift = false; refresh() }
    }

    private fun deleteOne() {
        val connection: InputConnection = currentInputConnection ?: return
        connection.deleteSurroundingText(1, 0)
    }

    private fun handleEnter() {
        val connection = currentInputConnection ?: return
        val action = currentInputEditorInfo?.imeOptions?.and(EditorInfo.IME_MASK_ACTION) ?: EditorInfo.IME_ACTION_NONE
        if (action != EditorInfo.IME_ACTION_NONE && action != EditorInfo.IME_ACTION_UNSPECIFIED) {
            connection.performEditorAction(action)
        } else {
            connection.commitText("\n", 1)
        }
    }

    private fun refresh() {
        setInputView(buildKeyboard())
    }

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()
}
