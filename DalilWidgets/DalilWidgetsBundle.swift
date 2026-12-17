//
//  DalilWidgetsBundle.swift
//  DalilWidgets
//
//  Created by Muath Omarieh on 17/12/2026.
//

import SwiftUI
import WidgetKit

/// Dalil's Home Screen, Lock Screen and Control Center widgets. They read only what the app saved in
/// the shared App Group (`WidgetSnapshot`) and open the app through `dalil://` links (`DeepLink`).
@main
struct DalilWidgetsBundle: WidgetBundle {
  var body: some Widget {
    PlaceOfTheDayWidget()
    AskOryxWidget()
    EmergencyWidget()
    EmergencyControl()
  }
}
