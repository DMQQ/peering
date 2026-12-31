package pl.dmq.peering.sshj

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.util.Base64

class SshKeysTest {
    private fun problemOf(action: () -> Unit): SshKeyProblem {
        try {
            action()
        } catch (problem: SshKeyProblem) {
            return problem
        }
        throw AssertionError("expected a problem")
    }

    private fun keygen(vararg args: String): Pair<String, String>? {
        val dir = Files.createTempDirectory("keys").toFile()
        val file = File(dir, "k")
        val done = try {
            ProcessBuilder(listOf("ssh-keygen", "-q") + args + listOf("-f", file.path)).redirectErrorStream(true).start().waitFor()
        } catch (_: java.io.IOException) {
            return null
        }
        if (done != 0) return null
        return file.readText() to File(dir, "k.pub").readText().trim()
    }

    @Test
    fun aGeneratedKeyIsEd25519AndReadsBackToTheSamePublicLine() {
        val pair = SshKeys.generate("phone")
        assertEquals("ssh-ed25519", pair.algorithm)
        assertEquals("phone", pair.comment)
        assertTrue(pair.privateKey.startsWith("-----BEGIN OPENSSH PRIVATE KEY-----"))
        assertEquals(pair.publicKey.substringBefore(" phone"), SshKeys.read(pair.privateKey, null).publicKey)
    }

    @Test
    fun twoGeneratedKeysDiffer() {
        assertTrue(SshKeys.generate().publicKey != SshKeys.generate().publicKey)
    }

    @Test
    fun anImportedOpenSshKeyYieldsTheLineSshKeygenPrints() {
        val (private, public) = keygen("-t", "ed25519", "-N", "", "-C", "me@laptop") ?: return assumeTrue(false)
        assertEquals(public.substringBeforeLast(" "), SshKeys.read(private, null).publicKey)
    }

    @Test
    fun anImportedRsaKeyIsAccepted() {
        val (private, public) = keygen("-t", "rsa", "-b", "2048", "-N", "") ?: return assumeTrue(false)
        val pair = SshKeys.read(private, null)
        assertEquals("ssh-rsa", pair.algorithm)
        assertEquals(public.split(" ")[1], pair.publicKey.split(" ")[1])
    }

    @Test
    fun aKeyWithAPassphraseNeedsItAndRefusesAWrongOne() {
        val (private, public) = keygen("-t", "ed25519", "-N", "secret") ?: return assumeTrue(false)
        assertTrue(problemOf { SshKeys.read(private, null) } is SshKeyProblem.PassphraseNeeded)
        assertTrue(problemOf { SshKeys.read(private, "guess") } is SshKeyProblem.PassphraseWrong)
        val pair = SshKeys.read(private, "secret")
        assertEquals("secret", pair.passphrase)
        assertEquals(public.split(" ")[1], pair.publicKey.split(" ")[1])
    }

    @Test
    fun aPublicKeyPastedForAPrivateOneIsRecognisedAsSuch() {
        assertTrue(problemOf { SshKeys.read("ssh-ed25519 AAAAC3Nza me@laptop", null) } is SshKeyProblem.NotAPrivateKey)
    }

    @Test
    fun aDamagedKeyIsMalformedRatherThanACrash() {
        val broken = "-----BEGIN OPENSSH PRIVATE KEY-----\nAAAA\n-----END OPENSSH PRIVATE KEY-----"
        assertTrue(problemOf { SshKeys.read(broken, null) } is SshKeyProblem.Malformed)
    }

    @Test
    fun aKeyPastedWithALetterThatIsNotBase64IsMalformedRatherThanACrash() {
        val lines = SshKeys.generate().privateKey.trim().lines()
        val broken = (listOf(lines[0], "!" + lines[1].drop(1)) + lines.drop(2)).joinToString("\n")
        assertTrue(problemOf { SshKeys.read(broken, null) } is SshKeyProblem.Malformed)
    }

    /** There is no passphrase to ask for: the key was never sealed with one. */
    @Test
    fun aKeyWhosePrivateHalfIsDamagedIsMalformedAndAsksForNoPassphrase() {
        val lines = SshKeys.generate().privateKey.trim().lines()
        val body = Base64.getDecoder().decode(lines.drop(1).dropLast(1).joinToString(""))
        // Magic, "none", "none", no options, one key, then the public half: the two check numbers follow.
        val checkNumbers = 15 + 8 + 8 + 4 + 4 + 4 + 51 + 4
        body[checkNumbers] = (body[checkNumbers].toInt() xor 0xFF).toByte()
        val damaged = listOf(lines.first(), Base64.getEncoder().encodeToString(body), lines.last()).joinToString("\n")
        assertTrue(problemOf { SshKeys.read(damaged, null) } is SshKeyProblem.Malformed)
        assertTrue(problemOf { SshKeys.read(damaged, "guess") } is SshKeyProblem.Malformed)
    }

    /** The library throws whatever its parsing trips over, not only what it declares. Anything else than a problem fails here. */
    @Test
    fun aKeyWithAnyByteDamagedIsReadOrRefusedAndNeverACrash() {
        val lines = SshKeys.generate().privateKey.trim().lines()
        val body = Base64.getDecoder().decode(lines.drop(1).dropLast(1).joinToString(""))
        for (index in body.indices) {
            val damaged = body.copyOf().also { it[index] = (it[index].toInt() xor 0xFF).toByte() }
            val text = listOf(lines.first(), Base64.getEncoder().encodeToString(damaged), lines.last()).joinToString("\n")
            try {
                SshKeys.read(text, null)
            } catch (_: SshKeyProblem) {
                continue
            }
        }
    }
}
