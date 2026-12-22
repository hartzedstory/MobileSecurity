//
//  IntegrityViolation.swift
//  MobileSecurity
//
//  Created by Perseverance on 4/26/26.
//

import Foundation

public enum IntegrityViolationType {
    case simulator
    case sideloaded
    case hasSuspiciousApp
    case hasSuspiciousSystemPaths
    case editableSystemFiles
    case hasSuspiciousSymlinks
    case hasSandboxViolation
    case suspiciousDYLD
    case unknown
    
    public var message: String {
        switch self {
        case .simulator:
            return "Ứng dụng đang chạy trên môi trường giả lập, không được phép sử dụng."
        case .sideloaded:
            return "Ứng dụng được cài đặt từ nguồn không chính thống."
        case .hasSuspiciousApp:
            return "Phát hiện ứng dụng đáng ngờ trên thiết bị."
        case .hasSuspiciousSystemPaths:
            return "Phát hiện đường dẫn hệ thống bất thường, thiết bị có thể đã bị can thiệp."
        case .editableSystemFiles:
            return "File hệ thống có thể bị chỉnh sửa, thiết bị có thể đã bị jailbreak."
        case .hasSuspiciousSymlinks:
            return "Phát hiện symbolic link đáng ngờ trên hệ thống."
        case .hasSandboxViolation:
            return "Phát hiện vi phạm sandbox, ứng dụng có thể đang bị tấn công."
        case .suspiciousDYLD:
            return "Phát hiện dynamic library đáng ngờ được inject vào ứng dụng."
        case .unknown:
            return "Phát hiện vi phạm toàn vẹn không xác định."
        }
    }
}

public enum IntegrityViolation {
    case secured
    case insecured(IntegrityViolationType)
}
