import Foundation

public enum AuthState: Equatable {
    case idle
    case authInProgress(pid: pid_t)
}
