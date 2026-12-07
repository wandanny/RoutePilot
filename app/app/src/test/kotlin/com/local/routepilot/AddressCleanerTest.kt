package com.local.routepilot

import com.local.routepilot.domain.AddressCleaner
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test

class AddressCleanerTest {
  @Test
  fun stripsAwbAndSectionHeaders() {
    val dirty = "No. 5, Lorong 8, Taman Kota Barat, SPXMY06141614199B, Buyer Details (FWD), 34000"
    val clean = AddressCleaner.clean(dirty, "34000")
    assertEquals("No. 5, Lorong 8, Taman Kota Barat, 34000", clean)
    assertFalse(clean.contains("SPXMY"))
    assertFalse(clean.contains("Buyer"))
  }

  @Test
  fun keepsRecipientPostcodeAndLotNumber() {
    val dirty = "Lot 14210, Jalan Perusahaan 6, Asam Kumbang, 34600, Postcode: 42500"
    val clean = AddressCleaner.clean(dirty, "34600")
    assertEquals("Lot 14210, Jalan Perusahaan 6, Asam Kumbang, 34600", clean)
  }

  @Test
  fun removesSenderPostcodeThatIsNotTheRecipientOne() {
    val dirty = "225, Jalan 8, Taman Sentosa, Tupai, 34000, 41050"
    val clean = AddressCleaner.clean(dirty, "34000")
    assertEquals("225, Jalan 8, Taman Sentosa, Tupai, 34000", clean)
  }

  @Test
  fun removesStrayRouteMarkers() {
    val dirty = "RUIXIN WOOL, Lot 14210, Jalan Perusahaan 6, M - M, 34600"
    val clean = AddressCleaner.clean(dirty, "34600")
    assertEquals("RUIXIN WOOL, Lot 14210, Jalan Perusahaan 6, 34600", clean)
  }
}
