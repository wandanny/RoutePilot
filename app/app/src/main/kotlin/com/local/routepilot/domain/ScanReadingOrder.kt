package com.local.routepilot.domain

object ScanReadingOrder {
  const val ON_DEVICE: String = "on_device"
  const val AI: String = "ai"

  fun useCloudFirst(mode: String): Boolean = mode == AI

  fun normalize(mode: String): String = if (mode == ON_DEVICE) ON_DEVICE else AI
}
