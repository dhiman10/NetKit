//
//  APIClientProtocol.swift
//  GitHubRepos
//
//  Created by Dhiman Das on 01.04.26.
//


import Foundation

protocol APIClientProtocol {
    func send<T: Decodable>(_ request: APIRequest) async throws -> T
}
