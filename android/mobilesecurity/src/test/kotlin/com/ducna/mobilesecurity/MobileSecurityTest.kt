package com.ducna.mobilesecurity

import android.app.Application
import androidx.test.core.app.ApplicationProvider
import com.ducna.mobilesecurity.integrity.Integrity
import com.ducna.mobilesecurity.integrity.IntegrityCheck
import com.ducna.mobilesecurity.integrity.IntegrityReport
import com.ducna.mobilesecurity.integrity.IntegrityViolation
import com.ducna.mobilesecurity.integrity.IntegrityViolationType
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

class IntegrityCheckTest {

    @Test
    fun `ALL contains every check`() {
        assertEquals(IntegrityCheck.entries.size, IntegrityCheck.ALL.size)
    }

    @Test
    fun `DEVICE excludes only the emulator check`() {
        assertFalse(IntegrityCheck.EMULATOR in IntegrityCheck.DEVICE)
        assertEquals(IntegrityCheck.ALL, IntegrityCheck.DEVICE + IntegrityCheck.EMULATOR)
    }

    @Test
    fun `every violation except UNKNOWN maps back to a check in ALL`() {
        IntegrityViolationType.entries
            .filter { it != IntegrityViolationType.UNKNOWN }
            .forEach { violation ->
                val check = violation.check
                assertNotNull("${violation.name} has no check", check)
                assertTrue("${violation.name} is not covered by ALL", check in IntegrityCheck.ALL)
            }
    }

    @Test
    fun `UNKNOWN maps to no check`() {
        assertNull(IntegrityViolationType.UNKNOWN.check)
    }

    @Test
    fun `every check is reachable from some violation`() {
        val covered = IntegrityViolationType.entries.mapNotNull { it.check }.toSet()
        assertEquals(IntegrityCheck.ALL, covered)
    }

    @Test
    fun `evaluation order covers every violation exactly once`() {
        val ordered = Integrity.EVALUATION_ORDER
        assertEquals(ordered.size, ordered.toSet().size)
        assertEquals(
            IntegrityViolationType.entries.filter { it != IntegrityViolationType.UNKNOWN }.toSet(),
            ordered.toSet()
        )
    }
}

class IntegrityViolationTest {

    @Test
    fun `Secured is secure`() {
        assertTrue(IntegrityViolation.Secured.isSecure)
        assertNull(IntegrityViolation.Secured.violationType)
    }

    @Test
    fun `Insecure carries its type`() {
        val result: IntegrityViolation = IntegrityViolation.Insecure(IntegrityViolationType.DEBUGGER)
        assertFalse(result.isSecure)
        assertEquals(IntegrityViolationType.DEBUGGER, result.violationType)
    }

    @Test
    fun `report without violations is secure`() {
        val report = IntegrityReport(emptyList(), IntegrityCheck.ALL)
        assertTrue(report.isSecure)
        assertNull(report.firstViolation)
    }

    @Test
    fun `report surfaces the first violation`() {
        val report = IntegrityReport(
            listOf(IntegrityViolationType.EMULATOR, IntegrityViolationType.DEBUGGER),
            IntegrityCheck.ALL
        )
        assertFalse(report.isSecure)
        assertEquals(IntegrityViolationType.EMULATOR, report.firstViolation)
    }
}

@RunWith(RobolectricTestRunner::class)
class IntegrityProbeTest {

    private val context: Application get() = ApplicationProvider.getApplicationContext()
    private val integrity = Integrity()

    @Test
    fun `skipping every check reports secure`() {
        assertTrue(integrity.evaluate(context, emptySet()).isSecure)
        assertTrue(integrity.audit(context, emptySet()).isSecure)
    }

    @Test
    fun `audit records the requested checks`() {
        val report = integrity.audit(context, setOf(IntegrityCheck.ROOT_BINARIES))
        assertEquals(setOf(IntegrityCheck.ROOT_BINARIES), report.checksPerformed)
        assertTrue(
            report.violations.all { it == IntegrityViolationType.ROOT_BINARIES }
        )
    }

    @Test
    fun `evaluate and audit agree on the first violation`() {
        assertEquals(
            integrity.evaluate(context, IntegrityCheck.ALL).violationType,
            integrity.audit(context, IntegrityCheck.ALL).firstViolation
        )
    }

    @Test
    fun `an app with no recorded installer counts as sideloaded`() {
        // Robolectric reports no install source, which is what a sideloaded APK
        // looks like: absence of a trusted installer must fail, not pass.
        assertTrue(integrity.isSideloaded(context))
    }

    @Test
    fun `a trusted installer is accepted`() {
        org.robolectric.Shadows.shadowOf(context.packageManager)
            .setInstallSourceInfo(context.packageName, "com.android.vending", "com.android.vending")
        assertFalse(Integrity().isSideloaded(context))
    }

    @Test
    fun `probes never throw on a clean environment`() {
        // Each probe touches the filesystem or the framework; none may escape an
        // exception to the caller, whatever the device denies.
        integrity.isEmulator()
        integrity.hasRootBinary()
        integrity.hasSuspiciousApp(context)
        integrity.hasSuspiciousSystemPath()
        integrity.hasWritableSystemPath()
        integrity.hasTestKeys()
        integrity.hasDangerousProperty()
        integrity.hasInjectedLibrary()
        integrity.isDebuggerAttached(context)
        integrity.isSideloaded(context)
        integrity.isSelinuxPermissive()
    }
}

@RunWith(RobolectricTestRunner::class)
class ViolationMessageTest {

    private val context: Application get() = ApplicationProvider.getApplicationContext()

    @Test
    fun `every violation has a non-empty localized message`() {
        IntegrityViolationType.entries.forEach { violation ->
            assertTrue(
                "Missing message for ${violation.name}",
                violation.message(context).isNotEmpty()
            )
        }
    }

    @Test
    fun `alert falls back to the violation message`() {
        val alert = AlertConfiguration()
        assertEquals(
            IntegrityViolationType.SIDELOADED.message(context),
            alert.message(context, IntegrityViolationType.SIDELOADED)
        )
        assertTrue(alert.title(context).isNotEmpty())
        assertTrue(alert.exitActionTitle(context).isNotEmpty())
    }

    @Test
    fun `alert message provider overrides the default`() {
        val alert = AlertConfiguration(messageProvider = { "custom" })
        assertEquals("custom", alert.message(context, IntegrityViolationType.SIDELOADED))
    }

    @Test
    fun `alert message provider can fall back`() {
        val alert = AlertConfiguration(messageProvider = { null })
        assertEquals(
            IntegrityViolationType.DEBUGGER.message(context),
            alert.message(context, IntegrityViolationType.DEBUGGER)
        )
    }
}

class ConfigurationTest {

    @After
    fun tearDown() {
        MobileSecurity.configuration = MobileSecurityConfiguration()
    }

    @Test
    fun `defaults are safe`() {
        val configuration = MobileSecurityConfiguration()
        assertEquals(IntegrityCheck.ALL, configuration.checks)
        assertEquals(ViolationPolicy.Report, configuration.violationPolicy)
        assertNull(configuration.onViolation)
        assertEquals(IntegrityCheck.DEFAULT_TRUSTED_INSTALLERS, configuration.trustedInstallers)
    }

    @Test
    fun `configuration round-trips`() {
        MobileSecurity.configuration = MobileSecurity.configuration.copy(
            checks = IntegrityCheck.DEVICE,
            violationPolicy = ViolationPolicy.Alert
        )
        assertEquals(IntegrityCheck.DEVICE, MobileSecurity.configuration.checks)
        assertEquals(ViolationPolicy.Alert, MobileSecurity.configuration.violationPolicy)
    }
}
