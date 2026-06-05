//
//  APIConfig.swift
//  GitHubRepos
//
//  Created by Dhiman Das on 01.04.26.
//


import Foundation

public enum APIConfig {

    /// Default base URL used by all clients unless overridden per-instance.
    /// Set this at app startup.
    nonisolated(unsafe) public static var baseURL: String = ""

    /// Default request timeout in seconds. Defaults to 30.
    nonisolated(unsafe) public static var timeoutInterval: TimeInterval = 30
}
