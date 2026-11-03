//
//  Array.swift
//  Dalil
//
//  Created by Muath Omarieh on 16/02/2026.
//

import Foundation

extension Array {
  
  /// For example: if count = 25 -> stride result [0,10,20]
  func chunked(into size: Int) -> [[Element]] {
    return stride(from: 0, to: count, by: size).map {
      Array(self[$0 ..< Swift.min($0 + size, count)]) /// 0 -> 10 , 10 -> 20, 20 -> 25
    }
  }
}
