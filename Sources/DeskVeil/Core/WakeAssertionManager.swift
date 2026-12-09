import Foundation
import IOKit.pwr_mgt

final class WakeAssertionManager {
    private var systemAssertionID: IOPMAssertionID = 0
    private var displayAssertionID: IOPMAssertionID = 0
    private var hasSystemAssertion = false
    private var hasDisplayAssertion = false

    func activate(keepSystemAwake: Bool, keepDisplayAwake: Bool) -> (systemOK: Bool, displayOK: Bool) {
        releaseAll()
        var sysOK = true
        var dispOK = true

        if keepSystemAwake {
            var id: IOPMAssertionID = 0
            let res = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "DeskVeil 锁定期间保持后台任务运行" as CFString,
                &id
            )
            if res == kIOReturnSuccess {
                systemAssertionID = id
                hasSystemAssertion = true
            } else {
                sysOK = false
            }
        }

        if keepSystemAwake && keepDisplayAwake {
            var id: IOPMAssertionID = 0
            let res = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "DeskVeil 锁定期间保持屏幕常亮" as CFString,
                &id
            )
            if res == kIOReturnSuccess {
                displayAssertionID = id
                hasDisplayAssertion = true
            } else {
                dispOK = false
            }
        }

        return (sysOK, dispOK)
    }

    func releaseAll() {
        if hasDisplayAssertion {
            IOPMAssertionRelease(displayAssertionID)
            displayAssertionID = 0
            hasDisplayAssertion = false
        }
        if hasSystemAssertion {
            IOPMAssertionRelease(systemAssertionID)
            systemAssertionID = 0
            hasSystemAssertion = false
        }
    }

    deinit {
        releaseAll()
    }
}
