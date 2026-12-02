//
//  ServerSentEvents.swift
//  Dalil
//
//  Created by Muath Omarieh on 02/12/2026.
//

import Foundation

/// One Server-Sent Event: `event: <name>` plus its `data:` lines joined with "\n".
nonisolated struct ServerSentEvent: Hashable, Sendable {
  var event: String
  var data: String
}

/// Incremental SSE parser (https://html.spec.whatwg.org/multipage/server-sent-events.html).
/// Feed it one line at a time (without the line break); a blank line completes an event.
/// `URLSession.AsyncBytes.lines` can't be used: it skips the blank lines that end events.
nonisolated struct ServerSentEventParser: Sendable {

  // MARK: - Private Properties
  private var event = ""
  private var dataLines: [String] = []
  private var lineBuffer: [UInt8] = []

  // MARK: - Init
  init() {}

  // MARK: - Parsing

  /// Feeds raw bytes; returns the events completed by them. Lines split across calls are kept.
  mutating func consume(bytes: some Sequence<UInt8>) -> [ServerSentEvent] {
    var events: [ServerSentEvent] = []
    for byte in bytes {
      if byte == UInt8(ascii: "\n") {
        // Bytes are decoded per line, so multi-byte (Arabic) characters are never cut in half.
        if let event = consume(line: String(decoding: lineBuffer, as: UTF8.self)) {
          events.append(event)
        }
        lineBuffer.removeAll(keepingCapacity: true)
      } else {
        lineBuffer.append(byte)
      }
    }
    return events
  }

  /// Feeds one line; returns an event when the line is blank and an event was pending.
  mutating func consume(line rawLine: String) -> ServerSentEvent? {
    let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
    if line.isEmpty { return dispatch() }
    if line.hasPrefix(":") { return nil }

    let field: Substring
    var value: Substring
    if let colon = line.firstIndex(of: ":") {
      field = line[..<colon]
      value = line[line.index(after: colon)...]
      if value.hasPrefix(" ") { value = value.dropFirst() }
    } else {
      field = Substring(line)
      value = ""
    }
    switch field {
    case "event": event = String(value)
    case "data": dataLines.append(String(value))
    default: break
    }
    return nil
  }

  /// The stream ended: returns a last event that had no closing blank line.
  mutating func finish() -> ServerSentEvent? {
    if !lineBuffer.isEmpty {
      _ = consume(line: String(decoding: lineBuffer, as: UTF8.self))
      lineBuffer.removeAll()
    }
    return dispatch()
  }

  // MARK: - Private Methods
  private mutating func dispatch() -> ServerSentEvent? {
    defer {
      event = ""
      dataLines = []
    }
    guard !dataLines.isEmpty || !event.isEmpty else { return nil }
    return ServerSentEvent(event: event.isEmpty ? "message" : event, data: dataLines.joined(separator: "\n"))
  }
}
