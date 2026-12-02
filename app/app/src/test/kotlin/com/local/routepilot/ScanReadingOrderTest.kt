package com.local.routepilot

import com.local.routepilot.domain.ScanReadingOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ScanReadingOrderTest {
  @Test
  fun aiModeUsesCloudFirst() {
    assertTrue(ScanReadingOrder.useCloudFirst(ScanReadingOrder.AI))
  }

  @Test
  fun onDeviceModeDoesNotUseCloudFirst() {
    assertFalse(ScanReadingOrder.useCloudFirst(ScanReadingOrder.ON_DEVICE))
  }

  @Test
  fun unknownValueFallsBackToOnDevice() {
    assertFalse(ScanReadingOrder.useCloudFirst("something-else"))
    assertEquals(ScanReadingOrder.AI, ScanReadingOrder.normalize("something-else"))
    assertEquals(ScanReadingOrder.ON_DEVICE, ScanReadingOrder.normalize(ScanReadingOrder.ON_DEVICE))
  }
}
