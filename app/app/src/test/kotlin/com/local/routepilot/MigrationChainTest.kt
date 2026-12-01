package com.local.routepilot

import androidx.sqlite.db.SupportSQLiteDatabase
import com.local.routepilot.data.MIGRATION_3_4
import com.local.routepilot.data.MIGRATION_4_5
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.lang.reflect.Proxy

class MigrationChainTest {
  private fun recordingDatabase(): Pair<SupportSQLiteDatabase, MutableList<String>> {
    val statements = mutableListOf<String>()
    val proxy = Proxy.newProxyInstance(
      SupportSQLiteDatabase::class.java.classLoader,
      arrayOf(SupportSQLiteDatabase::class.java),
    ) { _, method, args ->
      if (method.name == "execSQL" && args != null && args.isNotEmpty()) {
        statements.add(args[0] as String)
      }
      null
    }
    return proxy as SupportSQLiteDatabase to statements
  }

  @Test
  fun migrationChainCoversVersionsThreeToFive() {
    assertEquals(3, MIGRATION_3_4.startVersion)
    assertEquals(4, MIGRATION_3_4.endVersion)
    assertEquals(4, MIGRATION_4_5.startVersion)
    assertEquals(5, MIGRATION_4_5.endVersion)

    val (db, statements) = recordingDatabase()
    MIGRATION_3_4.migrate(db)
    MIGRATION_4_5.migrate(db)

    assertTrue(statements.any { it.contains("locked") })
    assertTrue(statements.any { it.contains("geocode_cache") })
    assertTrue(statements.any { it.contains("source") })
    assertTrue(statements.any { it.contains("rawText") })
    assertTrue(statements.any { it.contains("archivedAt") })
  }

  @Test
  fun migrationFourFiveIsAdditiveOnly() {
    val (db, statements) = recordingDatabase()
    MIGRATION_4_5.migrate(db)
    assertEquals(3, statements.size)
    assertTrue(statements.all { it.startsWith("ALTER TABLE stops ADD COLUMN") })
  }
}
