package com.basma.reminder.basma_reminder

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import java.io.File
import java.io.FileOutputStream

/**
 * مولّد تقارير PDF أصلية على أندرويد بدعم مثالي للغة العربية (RTL) والجداول المتعددة الصفحات بدون مكتبات خارجية.
 */
object BasmatiPdfGenerator {
    private const val PAGE_WIDTH = 595 // A4 width in pt
    private const val PAGE_HEIGHT = 842 // A4 height in pt
    private const val MARGIN = 32f

    @Suppress("UNCHECKED_CAST")
    fun generateMonthlyPdf(args: Map<String, Any?>): String {
        val outputPath = (args["outputPath"] as? String)
            ?: throw IllegalArgumentException("Missing outputPath")
        val isEn = (args["isEn"] as? Boolean) ?: false
        val title = (args["title"] as? String) ?: "بصمتي — تقرير الحضور الشهري"
        val subtitle = (args["subtitle"] as? String) ?: ""
        val generatedAt = (args["generatedAt"] as? String) ?: ""
        val kpis = (args["kpis"] as? List<Map<String, Any?>>) ?: emptyList()
        val hasFinancial = (args["hasFinancial"] as? Boolean) ?: false
        val financialText = (args["financialText"] as? String) ?: ""
        val rows = (args["rows"] as? List<Map<String, Any?>>) ?: emptyList()

        val document = PdfDocument()
        val contentWidth = PAGE_WIDTH - (MARGIN * 2)

        val bgHeaderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#0D6E6E") }
        val cardPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#F0F7F7") }
        val cardBorderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#C2E0E0")
            style = Paint.Style.STROKE
            strokeWidth = 1f
        }
        val finBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#FFF8E1") }
        val tableHeaderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#0F766E") }
        val rowAltPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#F7FAFA") }
        val linePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#DDE6E6")
            strokeWidth = 0.7f
        }

        val titlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 18f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val subPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#CCF2F1")
            textSize = 12f
        }
        val kpiValuePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#0D6E6E")
            textSize = 13f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val kpiLabelPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#475569")
            textSize = 9.5f
        }
        val finPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#78350F")
            textSize = 10f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val tblHeadPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            textSize = 9.5f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val cellPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#1E293B")
            textSize = 9f
        }
        val latePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#B91C1C")
            textSize = 9f
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
        }
        val footerPaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.parseColor("#64748B")
            textSize = 8.5f
        }

        // Columns (total width = contentWidth = 531pt)
        val colWeights = floatArrayOf(0.18f, 0.14f, 0.14f, 0.25f, 0.12f, 0.17f)
        val headers = if (isEn) {
            listOf("Date", "Time", "Event", "Location", "Late", "Status")
        } else {
            listOf("التاريخ", "الوقت", "الحدث", "الموقع", "التأخير", "الحالة")
        }

        fun drawStaticText(
            canvas: Canvas,
            text: String,
            paint: TextPaint,
            x: Float,
            y: Float,
            width: Float,
            align: Layout.Alignment,
        ): Float {
            val safeWidth = width.toInt().coerceAtLeast(10)
            val layout = StaticLayout.Builder
                .obtain(text, 0, text.length, paint, safeWidth)
                .setAlignment(align)
                .setIncludePad(false)
                .build()
            canvas.save()
            canvas.translate(x, y)
            layout.draw(canvas)
            canvas.restore()
            return layout.height.toFloat()
        }

        fun drawTableHeader(canvas: Canvas, y: Float): Float {
            val h = 24f
            canvas.drawRoundRect(
                RectF(MARGIN, y, MARGIN + contentWidth, y + h),
                6f,
                6f,
                tableHeaderPaint,
            )
            var cursor = if (isEn) MARGIN else MARGIN + contentWidth
            for (i in headers.indices) {
                val w = contentWidth * colWeights[i]
                val x = if (isEn) cursor else cursor - w
                drawStaticText(canvas, headers[i], tblHeadPaint, x + 3f, y + 6f, w - 6f, Layout.Alignment.ALIGN_CENTER)
                cursor = if (isEn) cursor + w else cursor - w
            }
            return y + h
        }

        var pageNum = 1
        var pageInfo = PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, pageNum).create()
        var page = document.startPage(pageInfo)
        var canvas = page.canvas

        // Header banner
        val headerRect = RectF(MARGIN, MARGIN, MARGIN + contentWidth, MARGIN + 68f)
        canvas.drawRoundRect(headerRect, 12f, 12f, bgHeaderPaint)
        val mainAlign = if (isEn) Layout.Alignment.ALIGN_NORMAL else Layout.Alignment.ALIGN_OPPOSITE
        drawStaticText(canvas, title, titlePaint, MARGIN + 16f, MARGIN + 14f, contentWidth - 32f, mainAlign)
        drawStaticText(
            canvas,
            if (generatedAt.isNotEmpty()) "$subtitle  •  $generatedAt" else subtitle,
            subPaint,
            MARGIN + 16f,
            MARGIN + 42f,
            contentWidth - 32f,
            mainAlign,
        )

        var y = MARGIN + 82f

        // KPI grid (3 columns × 2 rows)
        val cols = 3
        val gap = 10f
        val kpiW = (contentWidth - gap * (cols - 1)) / cols
        val kpiH = 44f
        kpis.forEachIndexed { idx, item ->
            val r = idx / cols
            val c = if (isEn) idx % cols else (cols - 1 - (idx % cols))
            val x = MARGIN + c * (kpiW + gap)
            val cy = y + r * (kpiH + 8f)
            val rect = RectF(x, cy, x + kpiW, cy + kpiH)
            canvas.drawRoundRect(rect, 8f, 8f, cardPaint)
            canvas.drawRoundRect(rect, 8f, 8f, cardBorderPaint)
            val lbl = (item["label"] as? String) ?: ""
            val value = (item["value"] as? String) ?: ""
            drawStaticText(canvas, value, kpiValuePaint, x + 6f, cy + 7f, kpiW - 12f, Layout.Alignment.ALIGN_CENTER)
            drawStaticText(canvas, lbl, kpiLabelPaint, x + 6f, cy + 25f, kpiW - 12f, Layout.Alignment.ALIGN_CENTER)
        }
        val kpiRows = ((kpis.size + cols - 1) / cols).coerceAtLeast(1)
        y += kpiRows * (kpiH + 8f) + 6f

        // Financial / Overtime summary box
        if (hasFinancial && financialText.isNotEmpty()) {
            val finH = 30f
            canvas.drawRoundRect(RectF(MARGIN, y, MARGIN + contentWidth, y + finH), 8f, 8f, finBgPaint)
            drawStaticText(
                canvas,
                financialText,
                finPaint,
                MARGIN + 10f,
                y + 9f,
                contentWidth - 20f,
                Layout.Alignment.ALIGN_CENTER,
            )
            y += finH + 12f
        }

        // Table header
        y = drawTableHeader(canvas, y) + 2f

        val rowH = 22f
        val maxContentY = PAGE_HEIGHT - 48f

        fun finishPageFooter() {
            val footerText = if (isEn) {
                "Generated by Basmati App  •  Page $pageNum"
            } else {
                "تم الإنشاء عبر تطبيق بصمتي  •  صفحة $pageNum"
            }
            drawStaticText(
                canvas,
                footerText,
                footerPaint,
                MARGIN,
                PAGE_HEIGHT - 28f,
                contentWidth,
                Layout.Alignment.ALIGN_CENTER,
            )
            document.finishPage(page)
        }

        if (rows.isEmpty()) {
            val emptyTxt = if (isEn) "No attendance records for this month." else "لا توجد سجلات بصمة لهذا الشهر."
            drawStaticText(canvas, emptyTxt, cellPaint, MARGIN, y + 14f, contentWidth, Layout.Alignment.ALIGN_CENTER)
        } else {
            rows.forEachIndexed { idx, row ->
                if (y + rowH > maxContentY) {
                    finishPageFooter()
                    pageNum++
                    pageInfo = PdfDocument.PageInfo.Builder(PAGE_WIDTH, PAGE_HEIGHT, pageNum).create()
                    page = document.startPage(pageInfo)
                    canvas = page.canvas
                    y = drawTableHeader(canvas, MARGIN) + 2f
                }

                if (idx % 2 == 1) {
                    canvas.drawRect(MARGIN, y, MARGIN + contentWidth, y + rowH, rowAltPaint)
                }

                val values = listOf(
                    (row["date"] as? String) ?: "",
                    (row["time"] as? String) ?: "",
                    (row["event"] as? String) ?: "",
                    (row["location"] as? String) ?: "",
                    (row["late"] as? String) ?: "-",
                    (row["status"] as? String) ?: "",
                )
                var cursor = if (isEn) MARGIN else MARGIN + contentWidth
                for (i in values.indices) {
                    val w = contentWidth * colWeights[i]
                    val x = if (isEn) cursor else cursor - w
                    val paintToUse = if (i == 4 && values[i] != "-") latePaint else cellPaint
                    drawStaticText(canvas, values[i], paintToUse, x + 3f, y + 5f, w - 6f, Layout.Alignment.ALIGN_CENTER)
                    cursor = if (isEn) cursor + w else cursor - w
                }
                canvas.drawLine(MARGIN, y + rowH, MARGIN + contentWidth, y + rowH, linePaint)
                y += rowH
            }
        }

        finishPageFooter()

        val outFile = File(outputPath)
        outFile.parentFile?.mkdirs()
        FileOutputStream(outFile).use { fos ->
            document.writeTo(fos)
        }
        document.close()
        return outFile.absolutePath
    }
}
