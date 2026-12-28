//
//  PlaceDisplayTests.swift
//  DalilTests
//
//  Created by Muath Omarieh on 28/12/2026.
//

import Foundation
import Testing
@testable import Dalil

/// Opening hours, seasons and prices as Home, Details and the watch show them.
struct PlaceDisplayTests {

  private func place(_ slug: String) throws -> Place {
    try #require(SampleData.places.first { $0.id == slug })
  }

  private func date(_ year: Int, _ month: Int, _ day: Int) throws -> Date {
    try #require(Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12)))
  }

  // MARK: - Season

  @Test(arguments: [(5, 14, false), (5, 15, true), (7, 1, true), (9, 15, true), (9, 16, false), (12, 28, false)])
  func summerSeason(month: Int, day: Int, isOpen: Bool) throws {
    #expect(OpeningSeason(from: "05-15", to: "09-15").contains(try date(2027, month, day)) == isOpen)
  }

  @Test(arguments: [(10, 31, false), (11, 1, true), (1, 10, true), (3, 1, true), (3, 2, false)])
  func seasonAcrossNewYear(month: Int, day: Int, isOpen: Bool) throws {
    #expect(OpeningSeason(from: "11-01", to: "03-01").contains(try date(2027, month, day)) == isOpen)
  }

  @Test func seasonTextNeedsReadableDates() {
    #expect(OpeningSeason(from: "05-15", to: "09-15").text != nil)
    #expect(OpeningSeason(from: "May", to: "09-15").text == nil)
  }

  @Test func seasonalMarketOpensOnlyOnSummerFridays() throws {
    let souk = try place("souk-jara")
    let closed = DaySchedule(isOpen: false, openTime: nil, closeTime: nil).hoursText

    #expect(souk.hours(on: try date(2027, 7, 2)) == DaySchedule.timeRange(open: "10:00", close: "22:00"))
    #expect(souk.hours(on: try date(2027, 7, 3)) == closed, "a Saturday")
    #expect(souk.hours(on: try date(2027, 1, 1)) == closed, "a Friday out of season")
  }

  // MARK: - Hours and price

  @Test func openAllDayIsNotShownAsARange() throws {
    let allDay = DaySchedule(isOpen: true, openTime: "00:00", closeTime: "24:00").hoursText
    #expect(allDay.contains("24") && !allDay.contains("–"))
    #expect(try place("hashem-restaurant").todaysHours == allDay)
  }

  @Test func aRestaurantWithoutATicketIsNotFree() throws {
    let restaurant = try place("hashem-restaurant").priceText
    let market = try place("souk-jara").priceText

    #expect(restaurant != market)
    #expect(try place("petra").priceText.contains("50"))
  }
}
