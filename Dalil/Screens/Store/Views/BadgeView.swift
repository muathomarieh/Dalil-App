//
//  BadgeView.swift
//  CPGAA
//
//  Created by Muath Omarieh on 08/02/2026.
//

import SwiftUI

struct BadgeView: View {
  
    // MARK: - Properties
    let count: Int
    let backgroundColor: Color
    let textColor: Color
    let maxDisplayCount: Int
    
    init(
        count: Int,
        backgroundColor: Color = .red.opacity(0.7),
        textColor: Color = .white,
        maxDisplayCount: Int = 99
    ) {
        self.count = count
        self.backgroundColor = backgroundColor
        self.textColor = textColor
        self.maxDisplayCount = maxDisplayCount
    }
    
    // MARK: - Private Properties
    private var displayText: String {
        if count > maxDisplayCount {
            return "\(maxDisplayCount.formatted())+"
        } else {
            return count.formatted()
        }
    }
    
    private var badgeSize: CGFloat {
        if count > 999 {
            return 24
        } else if count > 99 {
            return 22
        } else if count > 9 {
            return 20
        } else {
            return 18
        }
    }
    
    // MARK: - Body
    var body: some View {
        if count > 0 {
            Text(displayText)
                .font(.system(size: 11, weight: .bold))
                .foregroundColor(textColor)
                .frame(minWidth: badgeSize, minHeight: badgeSize)
                .padding(.horizontal, count > 9 ? 4 : 0)
                .background(
                    Capsule()
                        .fill(backgroundColor)
                )
        }
    }
}

// MARK: - Preview
#Preview {
    VStack(spacing: 20) {
        HStack(spacing: 20) {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 0)
                    .offset(x: 8, y: -8)
            }
            
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 5)
                    .offset(x: 8, y: -8)
            }
            
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 42)
                    .offset(x: 8, y: -8)
            }
        }
        
        HStack(spacing: 20) {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 99)
                    .offset(x: 8, y: -8)
            }
            
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 100)
                    .offset(x: 8, y: -8)
            }
            
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 999)
                    .offset(x: 8, y: -8)
            }
        }
        
        HStack(spacing: 20) {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 1000)
                    .offset(x: 8, y: -8)
            }
            
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 3, backgroundColor: .blue)
                    .offset(x: 8, y: -8)
            }
            
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 150, backgroundColor: .green)
                    .offset(x: 8, y: -8)
            }
        }
        
        // Custom max display count
        HStack(spacing: 20) {
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
                BadgeView(count: 10, maxDisplayCount: 9)
                    .offset(x: 8, y: -8)
            }
            
            ZStack(alignment: .topTrailing) {
                Circle()
                    .fill(Color.gray.opacity(0.3))
                    .frame(width: 50, height: 50)
              BadgeView(count: 1000, backgroundColor: .orange, maxDisplayCount: 999)
                    .offset(x: 8, y: -8)
            }
        }
    }
    .padding()
    .background(Color.gray.opacity(0.2))
}
