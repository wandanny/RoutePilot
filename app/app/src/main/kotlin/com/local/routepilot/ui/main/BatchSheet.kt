package com.local.routepilot.ui.main

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import com.local.routepilot.domain.Stop

@Composable
fun BatchSheet(
  batches: List<List<Stop>>,
  pendingStops: List<Stop>,
  batchIndex: Int,
  isLocked: Boolean,
  originOverride: String,
  onOriginChange: (String) -> Unit,
  onMoveStop: (Int, Int) -> Unit,
  onOpen: (Int) -> Unit,
  onNext: () -> Unit,
  onClose: () -> Unit,
) {
  Dialog(onDismissRequest = onClose) {
    Surface(
      modifier = Modifier.fillMaxWidth().heightIn(max = 680.dp),
      shape = RoundedCornerShape(20.dp),
      color = MaterialTheme.colorScheme.surface,
      tonalElevation = 2.dp,
    ) {
      Column(
        Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(24.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
      ) {
        Row(
          Modifier.fillMaxWidth(),
          horizontalArrangement = Arrangement.SpaceBetween,
          verticalAlignment = Alignment.CenterVertically,
        ) {
          Text("Google Maps", style = MaterialTheme.typography.headlineSmall)
          TextButton(
            onClick = onClose,
            modifier = Modifier.semantics { contentDescription = "Close batch sheet" },
          ) { Text("Close") }
        }
        if (batchIndex in batches.indices) {
          val current = batches[batchIndex]
          val offset = batches.take(batchIndex).sumOf { it.size }
          Text(
            "BATCH ${batchIndex + 1} OF ${batches.size}",
            style = MaterialTheme.typography.labelMedium,
            color = MaterialTheme.colorScheme.primary,
          )
          Text("${batches.size} batches of up to 9 stops. Open each batch in turn.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
          if (batchIndex == 0) {
            OutlinedTextField(
              originOverride,
              onOriginChange,
              label = { Text("Start from (blank = current GPS)") },
              singleLine = true,
              modifier = Modifier.fillMaxWidth(),
            )
          }
          if (isLocked) {
            Text(
              "Order locked — manual ↑/↓ still works here.",
              style = MaterialTheme.typography.bodyMedium,
              color = MaterialTheme.colorScheme.primary,
            )
          }
          Row(
            Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
          ) {
            batches.forEachIndexed { index, batch ->
              FilterChip(
                selected = index == batchIndex,
                onClick = { onOpen(index) },
                label = { Text("${index + 1} · ${batch.size}") },
                modifier = Modifier
                  .weight(1f)
                  .semantics { contentDescription = "Batch ${index + 1}, ${batch.size} stops" },
              )
            }
          }
          current.forEachIndexed { localIndex, stop ->
            val globalIndex = offset + localIndex
            Row(
              Modifier.fillMaxWidth(),
              horizontalArrangement = Arrangement.SpaceBetween,
              verticalAlignment = Alignment.CenterVertically,
            ) {
              Text(
                "${globalIndex + 1}. ${stop.label.ifBlank { stop.address }}",
                style = MaterialTheme.typography.bodyMedium,
                modifier = Modifier.weight(1f).padding(end = 8.dp),
              )
              TextButton(
                onClick = { onMoveStop(globalIndex, -1) },
                enabled = globalIndex > 0,
                modifier = Modifier.semantics { contentDescription = "Move batch stop up ${globalIndex + 1}" },
              ) { Text("↑") }
              TextButton(
                onClick = { onMoveStop(globalIndex, 1) },
                enabled = globalIndex < pendingStops.lastIndex,
                modifier = Modifier.semantics { contentDescription = "Move batch stop down ${globalIndex + 1}" },
              ) { Text("↓") }
            }
          }
          val unresolved = current.count { it.latitude == null || it.longitude == null }
          if (unresolved > 0) {
            Text(
              "$unresolved stop(s) have no pin; 34000 is appended so Google Maps can locate them.",
              style = MaterialTheme.typography.labelSmall,
              color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
          }
          Button(
            onClick = { onOpen(batchIndex) },
            modifier = Modifier
              .fillMaxWidth()
              .padding(top = 8.dp)
              .semantics { contentDescription = "Open batch ${batchIndex + 1}" },
          ) { Text("Open batch ${batchIndex + 1}") }
          if (batchIndex < batches.lastIndex) {
            OutlinedButton(
              onClick = onNext,
              modifier = Modifier
                .fillMaxWidth()
                .semantics { contentDescription = "Next batch" },
            ) { Text("Next batch") }
          }
        } else {
          Text("No pending stops.", style = MaterialTheme.typography.bodyLarge)
        }
      }
    }
  }
}
