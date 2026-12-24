package pl.dmq.peering.feature.connect

import org.junit.Test
import org.junit.Assert.assertEquals
import pl.dmq.peering.feature.pairing.PairingCodeScreen
import pl.dmq.peering.feature.pairing.PairingMessage
import pl.dmq.peering.ui.kit.GuideStepState

class FirstConnectionStepsTest {
    @Test
    fun beforeAChoiceOnlyTheChooseStepCanBeCurrent() {
        assertEquals(FirstConnectionSteps(GuideStepState.Pending, GuideStepState.Pending, GuideStepState.Pending), firstConnectionSteps(null, listReady = false))
        assertEquals(FirstConnectionSteps(GuideStepState.Current, GuideStepState.Pending, GuideStepState.Pending), firstConnectionSteps(null, listReady = true))
    }

    @Test
    fun connectingKeepsTheChooseStepCurrent() {
        assertEquals(GuideStepState.Current, firstConnectionSteps(PairingCodeScreen.Connecting, listReady = true).choose)
    }

    @Test
    fun enteringTheCodeMakesTheCodeStepCurrent() {
        val steps = firstConnectionSteps(PairingCodeScreen.EnteringCode(attempts = 0, error = null), listReady = true)
        assertEquals(FirstConnectionSteps(GuideStepState.Done, GuideStepState.Current, GuideStepState.Pending), steps)
    }

    @Test
    fun waitingForTheComputerMakesApproveCurrent() {
        assertEquals(FirstConnectionSteps(GuideStepState.Done, GuideStepState.Done, GuideStepState.Current), firstConnectionSteps(PairingCodeScreen.Waiting, listReady = true))
    }

    @Test
    fun aFinishedPairingTicksEverything() {
        assertEquals(FirstConnectionSteps(GuideStepState.Done, GuideStepState.Done, GuideStepState.Done), firstConnectionSteps(PairingCodeScreen.Done, listReady = true))
    }

    @Test
    fun aFailedPairingGoesBackToChoosing() {
        val steps = firstConnectionSteps(PairingCodeScreen.Failed(PairingMessage.Unreachable), listReady = true)
        assertEquals(FirstConnectionSteps(GuideStepState.Current, GuideStepState.Pending, GuideStepState.Pending), steps)
    }

    @Test
    fun theStepKeptInViewFollowsThePhase() {
        assertEquals(1, currentStep(null, ticked = 0))
        assertEquals(3, currentStep(null, ticked = 2))
        assertEquals(3, currentStep(PairingCodeScreen.Connecting, ticked = 2))
        assertEquals(4, currentStep(PairingCodeScreen.EnteringCode(attempts = 0, error = null), ticked = 2))
        assertEquals(5, currentStep(PairingCodeScreen.Waiting, ticked = 2))
        assertEquals(5, currentStep(PairingCodeScreen.Done, ticked = 2))
    }
}
