package com.local.routepilot.ui.scan

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Matrix
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageCapture
import androidx.camera.core.ImageCaptureException
import androidx.camera.core.ImageProxy
import androidx.camera.view.CameraController
import androidx.camera.view.LifecycleCameraController
import androidx.camera.view.PreviewView
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.ui.window.Dialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.google.mlkit.vision.barcode.BarcodeScanning
import com.google.mlkit.vision.common.InputImage
import com.local.routepilot.data.AiSettings
import com.local.routepilot.domain.ScanReadingOrder
import com.local.routepilot.domain.ScreenshotStop
import kotlinx.coroutines.launch
import org.koin.androidx.compose.koinViewModel
import java.util.concurrent.Executors

private fun vibrate(context: Context) {
  val vibrator = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator ?: return
  if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
    vibrator.vibrate(VibrationEffect.createOneShot(180, VibrationEffect.DEFAULT_AMPLITUDE))
  } else {
    @Suppress("DEPRECATION")
    vibrator.vibrate(180)
  }
}

@Composable
fun LabelScannerScreen(
  onClose: () -> Unit,
  onOpenStop: (Long) -> Unit = {},
  onMarkDone: (Long) -> Unit = {},
) {
  val context = LocalContext.current
  val viewModel: ScanViewModel = koinViewModel()
  val state by viewModel.uiState.collectAsState(ScanUiState())
  val sourceLabel by viewModel.sourceLabel.collectAsState("")
  var cameraGranted by remember {
    mutableStateOf(
      ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED,
    )
  }
  var showCameraRationale by remember { mutableStateOf(false) }
  val permissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
    cameraGranted = it
    if (!it) showCameraRationale = true
  }
  val libraryLauncher = rememberLauncherForActivityResult(ActivityResultContracts.GetMultipleContents()) { uris ->
    if (uris.isNotEmpty()) viewModel.processBatch(context, uris)
  }
  val screenshotLauncher = rememberLauncherForActivityResult(ActivityResultContracts.GetMultipleContents()) { uris ->
    if (uris.isNotEmpty()) viewModel.processScreenshots(context, uris)
  }
  val screenshotRows by viewModel.screenshotRows.collectAsState(emptyList())
  val scope = rememberCoroutineScope()
  val reduceMotion = remember {
    runCatching {
      Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    }.getOrDefault(false)
  }

  LaunchedEffect(Unit) {
    if (!cameraGranted) permissionLauncher.launch(Manifest.permission.CAMERA)
  }
  LaunchedEffect(state.message) {
    state.message?.let {
      Toast.makeText(context, it, Toast.LENGTH_SHORT).show()
      viewModel.consumeMessage()
    }
  }

  Column(Modifier.fillMaxSize().padding(16.dp).navigationBarsPadding()) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
      Text(if (state.bagMode) "Bag sort" else "Scan label", style = MaterialTheme.typography.headlineSmall)
      Row {
        TextButton(
          onClick = { viewModel.setBagMode(!state.bagMode) },
          modifier = Modifier.semantics { contentDescription = "Toggle bag sort mode" },
        ) { Text(if (state.bagMode) "Label scan" else "Bag sort") }
        TextButton(
          onClick = { viewModel.releasePhoto(); onClose() },
          modifier = Modifier.semantics { contentDescription = "Close scanner" },
        ) { Text("Close") }
      }
    }
    if (sourceLabel.isNotBlank()) {
      AssistChip(
        onClick = {},
        label = { Text(sourceLabel) },
        modifier = Modifier.padding(top = 8.dp).semantics { contentDescription = "Label read by $sourceLabel" },
      )
    }

    if (state.bagMode) {
      if (cameraGranted) {
        Box(Modifier.weight(1f)) {
          BagSortCameraView(
            match = state.bagMatch,
            message = state.bagMessage,
            onBarcode = { raw ->
              scope.launch {
                if (viewModel.lookupBagBarcode(raw) != null) vibrate(context)
              }
            },
            onExit = { viewModel.setBagMode(false) },
          )
        }
      } else {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.Center) {
          Text("Camera permission is needed to scan parcel barcodes.")
          Button(onClick = { permissionLauncher.launch(Manifest.permission.CAMERA) }) { Text("Grant camera") }
        }
      }
    } else {
      when (state.phase) {
        ScanPhase.CAMERA -> {
          if (cameraGranted) {
            Box(Modifier.weight(1f)) {
              CameraView(
                sessionCount = state.sessionCount,
                onCapture = { viewModel.process(it) },
                onPickFromLibrary = { libraryLauncher.launch("image/*") },
                onPickScreenshots = { screenshotLauncher.launch("image/*") },
              )
            }
          } else {
            Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center) {
              Text("Camera permission is needed to read parcel labels.")
              Button(
                onClick = { permissionLauncher.launch(Manifest.permission.CAMERA) },
                modifier = Modifier.semantics { contentDescription = "Grant camera permission" },
              ) { Text("Grant camera") }
            }
          }
        }

        ScanPhase.CONFIRM -> ConfirmScreen(state, viewModel)
        ScanPhase.DUPLICATE -> DuplicateScreen(state, viewModel, onOpenStop, onMarkDone)
        ScanPhase.ERROR -> ErrorScreen(state, viewModel)
        ScanPhase.SCREENSHOT_REVIEW -> ScreenshotReviewScreen(screenshotRows, viewModel)
      }
    }

    if (state.busy || state.cloudBusy) {
      Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
          if (!reduceMotion) {
            CircularProgressIndicator(modifier = Modifier.semantics { contentDescription = "Reading label" })
          }
          val status = state.progress.ifBlank { "Reading label…" }
          Text(status, modifier = Modifier.semantics { contentDescription = status })
        }
      }
    }
  }

  if (state.showConsent) {
    AlertDialog(
      onDismissRequest = { viewModel.dismissConsent() },
      title = { Text("Send label to AI?") },
      text = {
        Text(
          "AI scanning is now the default. With your consent, label images and shared text may be sent to " +
            "lucif.ai; addresses may be sent to Nominatim for geocoding and OSRM for route optimisation. " +
            "Your on-device result stays available if the call fails.",
        )
      },
      confirmButton = { TextButton(onClick = { viewModel.confirmConsent() }) { Text("Send label") } },
      dismissButton = { TextButton(onClick = { viewModel.dismissConsent() }) { Text("Cancel") } },
    )
  }

  if (state.openSettings) {
    AiSettingsDialog(
      configured = state.keyConfigured,
      onDismiss = { viewModel.closeSettings() },
      onSave = { viewModel.saveApiKey(it) },
    )
  }

  if (showCameraRationale) {
    AlertDialog(
      onDismissRequest = { showCameraRationale = false },
      title = { Text("Camera access") },
      text = { Text("RoutePilot uses the camera to photograph parcel labels. You can also pick a label photo from your gallery.") },
      confirmButton = {
        TextButton(onClick = {
          showCameraRationale = false
          permissionLauncher.launch(Manifest.permission.CAMERA)
        }) { Text("Grant camera") }
      },
      dismissButton = { TextButton(onClick = { showCameraRationale = false }) { Text("Not now") } },
    )
  }
}

private data class ScreenshotDraft(
  val name: String,
  val address: String,
  val postcode: String,
  val trackingId: String,
  val included: Boolean = true,
)

@Composable
private fun ScreenshotReviewScreen(
  rows: List<ScreenshotStop>,
  viewModel: ScanViewModel,
) {
  var drafts by remember(rows) {
    mutableStateOf(rows.map { ScreenshotDraft(it.name, it.address, it.postcode, it.trackingId) })
  }
  Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
    Text("Review imported stops", style = MaterialTheme.typography.titleMedium)
    Text(
      "Edit or untick any row before adding. Addresses are cleaned automatically.",
      style = MaterialTheme.typography.labelSmall,
      color = MaterialTheme.colorScheme.onSurfaceVariant,
    )
    drafts.forEachIndexed { index, draft ->
      Card(
        modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant),
      ) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
          Row(verticalAlignment = Alignment.CenterVertically) {
            Checkbox(
              checked = draft.included,
              onCheckedChange = { checked ->
                drafts = drafts.mapIndexed { i, item -> if (i == index) item.copy(included = checked) else item }
              },
            )
            Text("Stop ${index + 1}", style = MaterialTheme.typography.labelLarge)
          }
          OutlinedTextField(
            draft.name,
            { value -> drafts = drafts.mapIndexed { i, item -> if (i == index) item.copy(name = value) else item } },
            label = { Text("Recipient") },
            modifier = Modifier.fillMaxWidth(),
          )
          OutlinedTextField(
            draft.address,
            { value -> drafts = drafts.mapIndexed { i, item -> if (i == index) item.copy(address = value) else item } },
            label = { Text("Address") },
            modifier = Modifier.fillMaxWidth(),
          )
          Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(
              draft.postcode,
              { value -> drafts = drafts.mapIndexed { i, item -> if (i == index) item.copy(postcode = value) else item } },
              label = { Text("Postcode") },
              modifier = Modifier.weight(1f),
            )
            OutlinedTextField(
              draft.trackingId,
              { value -> drafts = drafts.mapIndexed { i, item -> if (i == index) item.copy(trackingId = value) else item } },
              label = { Text("Tracking ID") },
              modifier = Modifier.weight(1f),
            )
          }
        }
      }
    }
    val selected = drafts.count { it.included && it.address.isNotBlank() }
    Row(Modifier.fillMaxWidth().padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      OutlinedButton(onClick = { viewModel.cancelScreenshotReview() }, modifier = Modifier.weight(1f)) {
        Text("Cancel")
      }
      Button(
        onClick = {
          viewModel.commitScreenshotRows(
            drafts.filter { it.included }.map {
              ScreenshotStop(it.name, it.address, it.postcode, it.trackingId)
            },
          )
        },
        enabled = selected > 0,
        modifier = Modifier.weight(1f),
      ) { Text("Add $selected stops") }
    }
  }
}

@Composable
private fun AiSettingsDialog(configured: Boolean, onDismiss: () -> Unit, onSave: (String) -> Unit) {
  val context = LocalContext.current
  val settings = remember(context) { AiSettings(context) }
  var key by remember { mutableStateOf("") }
  var readingMode by remember { mutableStateOf(settings.readingMode()) }
  AlertDialog(
    onDismissRequest = onDismiss,
    title = { Text("AI settings") },
    text = {
      Column {
        Text("Paste your lucif.ai API key. It is stored encrypted on this device and never shipped in the app.")
        if (configured) {
          Text("A key is already saved — leaving this blank keeps it.", style = MaterialTheme.typography.bodySmall)
        }
        OutlinedTextField(
          key,
          { key = it },
          label = { Text("API key") },
          visualTransformation = PasswordVisualTransformation(),
          modifier = Modifier.fillMaxWidth(),
        )
        Text("Reading order", style = MaterialTheme.typography.labelMedium)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
          FilterChip(
            selected = readingMode == ScanReadingOrder.ON_DEVICE,
            onClick = { readingMode = ScanReadingOrder.ON_DEVICE },
            label = { Text("On-device") },
          )
          FilterChip(
            selected = readingMode == ScanReadingOrder.AI,
            onClick = { readingMode = ScanReadingOrder.AI },
            label = { Text("AI") },
          )
        }
      }
    },
    confirmButton = {
      TextButton(onClick = {
        settings.saveReadingMode(readingMode)
        onSave(key)
      }) { Text("Save") }
    },
    dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
  )
}

@Composable
private fun CameraView(
  sessionCount: Int,
  onCapture: (Bitmap) -> Unit,
  onPickFromLibrary: () -> Unit,
  onPickScreenshots: () -> Unit,
) {
  val context = LocalContext.current
  val lifecycleOwner = LocalLifecycleOwner.current
  val controller = remember {
    LifecycleCameraController(context.applicationContext).apply {
      setEnabledUseCases(CameraController.IMAGE_CAPTURE)
    }
  }
  var torchOn by remember { mutableStateOf(false) }

  Box(Modifier.fillMaxSize()) {
    AndroidView(
      factory = { ctx ->
        PreviewView(ctx).apply {
          this.controller = controller
          controller.bindToLifecycle(lifecycleOwner)
        }
      },
      modifier = Modifier.fillMaxSize(),
    )

    Box(
      Modifier
        .matchParentSize()
        .padding(horizontal = 32.dp, vertical = 160.dp)
        .border(2.dp, Color.White, RoundedCornerShape(20.dp))
        .semantics { contentDescription = "Label guide frame" },
    )

    Column(
      Modifier.align(Alignment.BottomCenter).padding(bottom = 24.dp),
      horizontalAlignment = Alignment.CenterHorizontally,
      verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
      Text("Added this session: $sessionCount", color = Color.White)
      Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        OutlinedButton(
          onClick = {
            torchOn = !torchOn
            runCatching { controller.enableTorch(torchOn) }
          },
          modifier = Modifier.semantics { contentDescription = "Toggle torch" },
        ) { Text(if (torchOn) "Torch off" else "Torch on", color = Color.White) }
        Button(
          onClick = {
            controller.takePicture(ContextCompat.getMainExecutor(context), object : ImageCapture.OnImageCapturedCallback() {
              override fun onCaptureSuccess(image: ImageProxy) {
                try {
                  val matrix = Matrix().apply { postRotate(image.imageInfo.rotationDegrees.toFloat()) }
                  val bitmap = Bitmap.createBitmap(image.toBitmap(), 0, 0, image.width, image.height, matrix, true)
                  onCapture(bitmap)
                } finally {
                  image.close()
                }
              }

              override fun onError(exception: ImageCaptureException) {
                Toast.makeText(context, "Capture failed", Toast.LENGTH_SHORT).show()
              }
            })
          },
          modifier = Modifier.semantics { contentDescription = "Capture label photo" },
        ) { Text("Capture") }
        OutlinedButton(
          onClick = onPickFromLibrary,
          modifier = Modifier.semantics { contentDescription = "Choose label photo from gallery" },
        ) { Text("From gallery", color = Color.White) }
      }
      OutlinedButton(
        onClick = onPickScreenshots,
        modifier = Modifier.semantics { contentDescription = "Import list screenshot" },
      ) { Text("Import list screenshot", color = Color.White) }
    }
  }
}

@Composable
private fun BagSortCameraView(
  match: BagMatch?,
  message: String,
  onBarcode: (String) -> Unit,
  onExit: () -> Unit,
) {
  val context = LocalContext.current
  val lifecycleOwner = LocalLifecycleOwner.current
  val barcodeClient = remember { BarcodeScanning.getClient() }
  val executor = remember { Executors.newSingleThreadExecutor() }
  val currentBarcode by rememberUpdatedState(onBarcode)
  var lastSeen by remember { mutableStateOf("") }
  var lastSeenAt by remember { mutableStateOf(0L) }
  DisposableEffect(Unit) { onDispose { executor.shutdown() } }
  val controller = remember {
    LifecycleCameraController(context.applicationContext).apply {
      setEnabledUseCases(CameraController.IMAGE_ANALYSIS)
      setImageAnalysisAnalyzer(executor, ImageAnalysis.Analyzer { image ->
        val mediaImage = image.image
        if (mediaImage == null) {
          image.close()
          return@Analyzer
        }
        val input = InputImage.fromMediaImage(mediaImage, image.imageInfo.rotationDegrees)
        barcodeClient.process(input)
          .addOnSuccessListener { barcodes ->
            val raw = barcodes.firstNotNullOfOrNull { it.rawValue ?: it.displayValue }
            if (raw != null) {
              val now = System.currentTimeMillis()
              if (raw != lastSeen || now - lastSeenAt > 1500) {
                lastSeen = raw
                lastSeenAt = now
                currentBarcode(raw)
              }
            }
          }
          .addOnCompleteListener { image.close() }
      })
    }
  }
  Box(Modifier.fillMaxSize()) {
    AndroidView(
      factory = { ctx ->
        PreviewView(ctx).apply {
          this.controller = controller
          controller.bindToLifecycle(lifecycleOwner)
        }
      },
      modifier = Modifier.fillMaxSize(),
    )
    Box(
      Modifier.align(Alignment.Center).fillMaxWidth().padding(32.dp),
      contentAlignment = Alignment.Center,
    ) {
      val found = match
      if (found != null) {
        Surface(
          shape = RoundedCornerShape(24.dp),
          color = MaterialTheme.colorScheme.primaryContainer,
          modifier = Modifier.semantics { contentDescription = "Stop ${found.sequence}" },
        ) {
          Column(
            Modifier.padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(4.dp),
          ) {
            Text("STOP #${found.sequence}", style = MaterialTheme.typography.displayLarge,
              color = MaterialTheme.colorScheme.onPrimaryContainer)
            if (found.zone.isNotBlank()) {
              Text("Zone ${found.zone}", style = MaterialTheme.typography.headlineMedium,
                color = MaterialTheme.colorScheme.onPrimaryContainer)
            }
            Text(found.stop.label.ifBlank { found.stop.address }, style = MaterialTheme.typography.bodyMedium,
              color = MaterialTheme.colorScheme.onPrimaryContainer)
          }
        }
      } else {
        Surface(
          shape = RoundedCornerShape(20.dp),
          color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.9f),
        ) {
          Text(
            message.ifBlank { "Point the camera at a parcel barcode" },
            modifier = Modifier.padding(20.dp),
            style = MaterialTheme.typography.titleMedium,
          )
        }
      }
    }
    OutlinedButton(
      onClick = onExit,
      modifier = Modifier.align(Alignment.BottomCenter).padding(bottom = 24.dp)
        .semantics { contentDescription = "Exit bag sort mode" },
    ) { Text("Done sorting", color = Color.White) }
  }
}

@Composable
private fun ConfirmScreen(state: ScanUiState, viewModel: ScanViewModel) {
  Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
    Text("Confirm delivery", style = MaterialTheme.typography.headlineSmall)
    if (state.warnings.isNotEmpty()) {
      Card(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
        Text(
          "Check these fields: ${state.warnings.joinToString("; ")}",
          modifier = Modifier.padding(12.dp),
          color = MaterialTheme.colorScheme.error,
        )
      }
    }
    OutlinedTextField(state.name, { viewModel.update("name", it) }, label = { Text("Recipient") }, modifier = Modifier.fillMaxWidth())
    OutlinedTextField(state.address, { viewModel.update("address", it) }, label = { Text("Address") }, modifier = Modifier.fillMaxWidth())
    OutlinedTextField(state.postcode, { viewModel.update("postcode", it) }, label = { Text("Postcode") }, modifier = Modifier.fillMaxWidth())
    OutlinedTextField(state.phone, { viewModel.update("phone", it) }, label = { Text("Phone (if available)") }, modifier = Modifier.fillMaxWidth())

    if (state.warnings.isNotEmpty()) {
      Text("Recognised text", style = MaterialTheme.typography.titleSmall, modifier = Modifier.padding(top = 12.dp))
      Card(Modifier.fillMaxWidth()) {
        Text(state.rawText, modifier = Modifier.padding(12.dp))
      }
    }

    Row(Modifier.fillMaxWidth().padding(vertical = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      Button(onClick = { viewModel.save() }, modifier = Modifier.weight(1f)) { Text("Save stop") }
      OutlinedButton(onClick = { viewModel.backToCamera() }, modifier = Modifier.weight(1f)) { Text("Retake") }
    }
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      Button(
        onClick = { viewModel.improveWithAi() },
        enabled = !state.cloudBusy,
        modifier = Modifier.weight(1f),
      ) { Text(if (state.keyConfigured) "Improve with AI" else "Set AI key") }
      OutlinedButton(onClick = { viewModel.openSettings() }, modifier = Modifier.weight(1f)) { Text("AI settings") }
    }
    Text(
      "AI improvements this session: ${state.cloudCount}",
      style = MaterialTheme.typography.bodySmall,
      modifier = Modifier.padding(top = 8.dp),
    )
  }
}

@Composable
private fun DuplicateScreen(
  state: ScanUiState,
  viewModel: ScanViewModel,
  onOpenStop: (Long) -> Unit,
  onMarkDone: (Long) -> Unit,
) {
  val context = LocalContext.current
  LaunchedEffect(state.duplicate?.id) {
    if (state.duplicate != null) vibrate(context)
  }
  Dialog(onDismissRequest = { viewModel.backToCamera() }) {
    Surface(
      shape = RoundedCornerShape(20.dp),
      color = MaterialTheme.colorScheme.background,
    ) {
      Column(Modifier.padding(20.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        val duplicate = state.duplicate
        if (duplicate != null) {
          Text(
            "STOP #${duplicate.orderIndex + 1}",
            style = MaterialTheme.typography.displayLarge,
            color = MaterialTheme.colorScheme.primary,
            modifier = Modifier.semantics { contentDescription = "Stop ${duplicate.orderIndex + 1}" },
          )
          if (duplicate.zone.isNotBlank()) {
            Text("Zone ${duplicate.zone}", style = MaterialTheme.typography.titleLarge)
          }
        } else {
          Text("Duplicate tracking ID", style = MaterialTheme.typography.titleLarge)
        }
        Text(
          "This parcel is already on your route${state.trackingId.takeIf { it.isNotBlank() }?.let { " ($it)" } ?: ""}: " +
            "${duplicate?.label ?: duplicate?.address ?: "existing stop"}",
          style = MaterialTheme.typography.bodyMedium,
        )
        TextButton(onClick = {
          val id = duplicate?.id
          viewModel.backToCamera()
          if (id != null) onOpenStop(id)
        }) { Text("Open existing") }
        TextButton(onClick = {
          val id = duplicate?.id
          viewModel.backToCamera()
          if (id != null) onMarkDone(id)
        }) { Text("Mark Done") }
        TextButton(onClick = { viewModel.save() }) { Text("Add anyway") }
        TextButton(onClick = { viewModel.backToCamera() }) { Text("Skip") }
      }
    }
  }
}

@Composable
private fun ErrorScreen(state: ScanUiState, viewModel: ScanViewModel) {
  Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.Center) {
    Text("Could not read the label: ${state.message}", color = MaterialTheme.colorScheme.error)
    Button(onClick = { viewModel.backToCamera() }) { Text("Try again") }
  }
}
