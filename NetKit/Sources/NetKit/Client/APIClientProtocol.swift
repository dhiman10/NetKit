//
//  APIClientProtocol.swift
//  GitHubRepos
//
//  Created by Dhiman Das on 01.04.26.
//


import Foundation

public protocol APIClientProtocol {
    func send<T: Decodable & Sendable>(_ request: APIRequest) async throws -> T
    func sendVoid(_ request: APIRequest) async throws
    func sendData(_ request: APIRequest) async throws -> Data
}
