package com.local.routepilot

import android.content.Intent
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.lifecycle.lifecycleScope
import com.local.routepilot.data.MapsLinkResolver
import com.local.routepilot.domain.MapsLinkParser
import com.local.routepilot.domain.ShareParseResult
import com.local.routepilot.domain.StopDraft
import com.local.routepilot.domain.StopSource
import kotlinx.coroutines.launch
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.koin.android.ext.android.inject

const val EXTRA_INCOMING_DRAFT = "incoming_draft"

class ShareTargetActivity : ComponentActivity() {
  private val resolver: MapsLinkResolver by inject()

  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    val text = when (intent?.action) {
      Intent.ACTION_SEND -> intent.getStringExtra(Intent.EXTRA_TEXT).orEmpty()
      Intent.ACTION_VIEW -> intent.dataString.orEmpty()
      else -> ""
    }
    lifecycleScope.launch {
      runCatching { forward(text) }.onFailure {
        Toast.makeText(this@ShareTargetActivity, "Could not read the shared link", Toast.LENGTH_LONG).show()
        finish()
      }
    }
  }

  private suspend fun forward(text: String) {
    val draft = when (val parsed = MapsLinkParser.parse(text)) {
      is ShareParseResult.Ready -> parsed.draft
      is ShareParseResult.NeedsResolution -> {
        val resolvedUrl = resolver.resolve(parsed.url)
        when (val resolved = MapsLinkParser.parse(resolvedUrl)) {
          is ShareParseResult.Ready -> resolved.draft.copy(rawText = parsed.rawText)
          is ShareParseResult.Failed -> failedDraft(resolved.reason, parsed.rawText, text)
          is ShareParseResult.NeedsResolution -> failedDraft("This link could not be resolved", parsed.rawText, text)
        }
      }
      is ShareParseResult.Failed -> failedDraft(parsed.reason, parsed.rawText, text)
    }
    val intent = Intent(this, MainActivity::class.java).apply {
      putExtra(EXTRA_INCOMING_DRAFT, Json.encodeToString(draft))
      addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
    }
    startActivity(intent)
    finish()
  }

  private fun failedDraft(reason: String, rawText: String, text: String): StopDraft =
    StopDraft(
      rawText = rawText,
      failureReason = reason,
      source = if (text.startsWith("geo:", ignoreCase = true)) StopSource.GEO else StopSource.SHARE,
    )
}
