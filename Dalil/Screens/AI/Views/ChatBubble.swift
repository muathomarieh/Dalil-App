//
//  ChatBubble.swift
//  Dalil
//
//  Created by Muath Omarieh on 06/02/2026.
//

import SwiftUI

/// Rounded bubble with one square corner on the speaker's side.
struct ChatBubbleShape: Shape {
  var isFromCurrentUser: Bool
  var cornerRadius: CGFloat = 20
  
  func path(in rect: CGRect) -> Path {
    Path { path in
      
      if isFromCurrentUser {
        /// Right-aligned bubble (user's messages)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + cornerRadius))
        
        /// Top left corner
        path.addArc(
          center: CGPoint(x: rect.minX + cornerRadius, y: rect.minY + cornerRadius),
          radius: cornerRadius,
          startAngle: .degrees(180),
          endAngle: .degrees(270),
          clockwise: false
        )
        
        /// Top right corner
        path.addLine(to: CGPoint(x: rect.maxX - cornerRadius, y: rect.minY))
        path.addArc(
          center: CGPoint(x: rect.maxX - cornerRadius, y: rect.minY + cornerRadius),
          radius: cornerRadius,
          startAngle: .degrees(270),
          endAngle: .degrees(0),
          clockwise: false
        )
        
        /// Right side with tail
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        
        path.addLine(to: CGPoint(x: rect.minX + cornerRadius, y: rect.maxY))
        path.addArc(
          center: CGPoint(x: rect.minX + cornerRadius, y: rect.maxY - cornerRadius),
          radius: cornerRadius,
          startAngle: .degrees(90),
          endAngle: .degrees(180),
          clockwise: false
        )
        
        path.closeSubpath()
        
      } else {
        /// Left-aligned bubble (other's messages)
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + cornerRadius))
        
        
        /// Top left corner
        path.addArc(
          center: CGPoint(x: rect.minX + cornerRadius, y: rect.minY + cornerRadius),
          radius: cornerRadius,
          startAngle: .degrees(180),
          endAngle: .degrees(270),
          clockwise: false
        )
        
        /// Top right corner
        path.addLine(to: CGPoint(x: rect.maxX - cornerRadius, y: rect.minY))
        path.addArc(
          center: CGPoint(x: rect.maxX - cornerRadius, y: rect.minY + cornerRadius),
          radius: cornerRadius,
          startAngle: .degrees(270),
          endAngle: .degrees(0),
          clockwise: false
        )
        
        /// Bottom right corner
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cornerRadius))
        path.addArc(
          center: CGPoint(x: rect.maxX - cornerRadius, y: rect.maxY - cornerRadius),
          radius: cornerRadius,
          startAngle: .degrees(0),
          endAngle: .degrees(90),
          clockwise: false
        )
        
        /// Bottom left corner
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        
        path.closeSubpath()
      }
    }
    
  }
}

struct ChatBubble: View {

  // MARK: - Properties
  let message: String
  let isFromCurrentUser: Bool
  /// The guide is still thinking: shows animated dots instead of text.
  var isTyping = false
  /// A friendly error from the guide.
  var isError = false

  // MARK: - Body
  var body: some View {
    HStack(alignment: .bottom, spacing: Spacing.xs) {
      if isFromCurrentUser {
        Spacer(minLength: Spacing.xxxl)
      }

      content
        .padding(.horizontal, Spacing.md)
        .padding(.vertical, Spacing.sm)
        .foregroundStyle(isFromCurrentUser ? Color.white : Color.primary)
        .background {
          if isFromCurrentUser {
            ChatBubbleShape(isFromCurrentUser: true).fill(LinearGradient.coral)
              .flipsForRightToLeftLayoutDirection(true)
          } else {
            ChatBubbleShape(isFromCurrentUser: false).fill(Color(.secondarySystemBackground))
              .flipsForRightToLeftLayoutDirection(true)
          }
        }
        .accessibilityLabel(accessibilityText)

      if !isFromCurrentUser {
        Spacer(minLength: Spacing.xxxl)
      }
    }
    .padding(.horizontal)
  }
}

// MARK: - Content
private extension ChatBubble {

  @ViewBuilder
  var content: some View {
    if isTyping {
      Image(systemName: "ellipsis")
        .font(.title3.weight(.bold))
        .symbolEffect(.variableColor.iterative, options: .repeating)
        .foregroundStyle(.secondary)
        .frame(minHeight: 22)
    } else if isError {
      Label(message, systemImage: "exclamationmark.bubble")
        .foregroundStyle(.secondary)
    } else {
      Text(message)
        .textSelection(.enabled)
    }
  }

  var accessibilityText: Text {
    if isTyping { return Text("The guide is typing") }
    return isFromCurrentUser ? Text("You: \(message)") : Text("Guide: \(message)")
  }
}

// MARK: - Previews
#Preview {
  VStack(spacing: Spacing.md) {
    ChatBubble(message: "What should I eat in Amman?", isFromCurrentUser: true)
    ChatBubble(message: "Try mansaf, Jordan's national dish of lamb cooked in jameed and served over rice.", isFromCurrentUser: false)
    ChatBubble(message: "", isFromCurrentUser: false, isTyping: true)
    ChatBubble(message: "I can't reach the internet right now.", isFromCurrentUser: false, isError: true)
  }
  .padding(.vertical)
}
