//
//  LeftMessageBubble.swift
//  CPGAA
//
//  Created by Muath Omarieh on 06/02/2026.
//

import SwiftUI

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
  
  // MARK: - Body
  var body: some View {
    HStack(alignment: .bottom, spacing: 0) {
      if isFromCurrentUser {
        Spacer()
      }
      if !isFromCurrentUser {
        ProfileImage(imageUrl: nil, diameter: 30)
          .padding(.trailing, 8)
      }
      Text(message)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .foregroundColor(.white)
        .background(
          ChatBubbleShape(isFromCurrentUser: isFromCurrentUser)
            .fill(isFromCurrentUser ?
                  LinearGradient.coral :
                    LinearGradient(colors: [.gray],
                                   startPoint: .topLeading,
                                   endPoint: .bottomTrailing))
        )
      if isFromCurrentUser {
        ProfileImage(imageUrl: nil, diameter: 30)
          .padding(.leading, 8)
      }
      if !isFromCurrentUser {
        Spacer()
      }
    }
    .padding(.horizontal)
  }
}

#Preview {
  VStack(spacing: 16) {
    ChatBubble(message: "Basic principles of a healthy diet: Balance: Make sure your diet contains all the essential macro and micronutrients in the correct proportions...", isFromCurrentUser: false)
    
    ChatBubble(message: "Tell me more about it, please", isFromCurrentUser: true)
  }
  .padding(.vertical)
}
