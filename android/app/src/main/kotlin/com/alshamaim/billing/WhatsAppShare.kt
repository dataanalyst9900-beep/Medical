package com.alshamaim.billing

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.core.content.FileProvider
import java.io.File

/** Opens WhatsApp straight in the customer's chat with the bill PDF attached. */
object WhatsAppShare {
    private val apps = listOf("com.whatsapp", "com.whatsapp.w4b")

    /** Returns false when neither WhatsApp nor WhatsApp Business is installed. */
    fun share(context: Context, pdfPath: String, phoneDigits: String, message: String): Boolean {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.bills", File(pdfPath))
        for (app in apps) {
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "application/pdf"
                setPackage(app)
                putExtra(Intent.EXTRA_STREAM, uri)
                putExtra(Intent.EXTRA_TEXT, message)
                if (phoneDigits.isNotEmpty()) putExtra("jid", "$phoneDigits@s.whatsapp.net")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            try {
                context.startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                // try the next WhatsApp app
            }
        }
        return false
    }
}
