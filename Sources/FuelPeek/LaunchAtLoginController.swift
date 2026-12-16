import Foundation
import ServiceManagement

final class LaunchAtLoginController {
    private let service = SMAppService.mainApp

    var status: SMAppService.Status {
        service.status
    }

    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try service.register()
        } else {
            try service.unregister()
        }
    }
}
