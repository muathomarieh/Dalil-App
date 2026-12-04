//
//  PhotoCredit.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation

/// Attribution for a place photo taken from Wikimedia Commons (CC BY / CC BY-SA).
/// Generated from `art/place-images/CREDITS.md`; keep the two in sync when photos change.
nonisolated struct PhotoCredit: Identifiable, Hashable, Sendable {
  let title: String
  let author: String
  let license: String
  let licenseURL: URL
  let sourceURL: URL

  var id: URL { sourceURL }
}

extension PhotoCredit {
  static let all: [PhotoCredit] = [
    PhotoCredit(title: "The Monastery, Petra, Jordan4", author: "Diego Delso", license: "CC BY-SA 3.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:The_Monastery,_Petra,_Jordan4.jpg")!),
    PhotoCredit(title: "Camels in front of the tombs, Petra, Jordan", author: "Diego Delso", license: "CC BY-SA 3.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Camels_in_front_of_the_tombs,_Petra,_Jordan.jpg")!),
    PhotoCredit(title: "Al-Siq, Petra, Jordan3", author: "Diego Delso", license: "CC BY-SA 3.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Al-Siq,_Petra,_Jordan3.jpg")!),
    PhotoCredit(title: "Qusayr Amra", author: "Daniel Case", license: "CC BY-SA 3.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0/")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Qusayr_Amra.jpg")!),
    PhotoCredit(title: "Qusayr Amra dome with zodiac DSCF4893", author: "R Prazeres", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Qusayr_Amra_dome_with_zodiac_DSCF4893.jpg")!),
    PhotoCredit(title: "Qasr Amra-02-2010-gje", author: "Gerd Eichmann", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Qasr_Amra-02-2010-gje.jpg")!),
    PhotoCredit(title: "Qasr Kharana in Jordan", author: "High Contrast", license: "CC BY 3.0 DE",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by/3.0/de/deed.en")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Qasr_Kharana_in_Jordan.jpg")!),
    PhotoCredit(title: "Qasr Kharana courtyard", author: "Daniel Case", license: "CC BY-SA 3.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0/")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Qasr_Kharana_courtyard.jpg")!),
    PhotoCredit(title: "Qasr Kharana-06-2010-gje", author: "Gerd Eichmann", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Qasr_Kharana-06-2010-gje.jpg")!)
  ]
}
