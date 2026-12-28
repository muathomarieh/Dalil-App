//
//  PhotoCredit.swift
//  Dalil
//
//  Created by Muath Omarieh on 04/12/2026.
//

import Foundation

/// Attribution for a photo taken from Wikimedia Commons, shown in the app or used to make an AR model.
/// Generated from `art/place-images/CREDITS.md` and `art/models/_refs/CREDITS.md`; keep the two in sync when photos change.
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
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Qasr_Kharana-06-2010-gje.jpg")!),
    PhotoCredit(title: "Statues of Ain Ghazal 1", author: "Davide Mauro", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Statues_of_Ain_Ghazal_1.jpg")!),
    PhotoCredit(title: "Collection of the Jordan Museum 447", author: "Mohammad hajeer", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Collection_of_the_Jordan_Museum_447.jpg")!),
    PhotoCredit(title: "Human Ain Ghazal statue, the Jordan Museum, Amman", author: "Osama Shukir Muhammed Amin FRCP(Glasg)", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Human_Ain_Ghazal_statue,_the_Jordan_Museum,_Amman.jpg")!),
    PhotoCredit(title: "Desert plain and sandstone massifs, Wadi Rum, Jordan, 2018", author: "Middle East Minorities", license: "CC BY 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Desert_plain_and_sandstone_massifs,_Wadi_Rum,_Jordan,_2018.jpg")!),
    PhotoCredit(title: "Wadi Rum - Jordanie 07-2012 (7631213616)", author: "Grand Parc - Bordeaux, France", license: "CC BY-SA 2.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/2.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Wadi_Rum_-_Jordanie_07-2012_(7631213616).jpg")!),
    PhotoCredit(title: "Camels in Wadi Rum - Jordan, 2023", author: "Melissamarzo", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Camels_in_Wadi_Rum_-_Jordan,_2023.jpg")!),
    PhotoCredit(title: "King Abdullah I Mosque from balcony across the street", author: "Trldp", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:King_Abdullah_I_Mosque_from_balcony_across_the_street.jpg")!),
    PhotoCredit(title: "King Abdullah I Mosque (38)", author: "Justwiki", license: "CC BY 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:King_Abdullah_I_Mosque_(38).jpg")!),
    PhotoCredit(title: "King Abdullah I Mosque (1)", author: "Justwiki", license: "CC BY 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:King_Abdullah_I_Mosque_(1).jpg")!),
    PhotoCredit(title: "Royal Automobile Museum (52)", author: "Ankur Panchbudhe", license: "CC BY 2.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by/2.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Royal_Automobile_Museum_(52).jpg")!),
    PhotoCredit(title: "Automobilmuseum Amman 1", author: "Hosse", license: "CC BY-SA 3.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Automobilmuseum_Amman_1.JPG")!),
    PhotoCredit(title: "Royal Automobile Museum (22)", author: "Ankur Panchbudhe", license: "CC BY 2.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by/2.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Royal_Automobile_Museum_(22).jpg")!),
    PhotoCredit(title: "Hashem Restaurant Amman 1", author: "Freedom's Falcon", license: "CC BY-SA 3.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Hashem_Restaurant_Amman_1.jpg")!),
    PhotoCredit(title: "Houmous-Jordanie", author: "Ji-Elle", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Houmous-Jordanie.jpg")!),
    PhotoCredit(title: "Bowl of falafel", author: "EvanProdromou", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Bowl_of_falafel.jpg")!),
    PhotoCredit(title: "Souk Jara 4 Jul 2008 (2)", author: "Producer", license: "Public domain",
                licenseURL: URL(string: "https://creativecommons.org/publicdomain/mark/1.0/")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Souk_Jara_4_Jul_2008_(2).JPG")!),
    PhotoCredit(title: "Souk Jara 4 Jul 2008 (22)", author: "Producer", license: "CC BY-SA 3.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Souk_Jara_4_Jul_2008_(22).JPG")!),
    PhotoCredit(title: "Souk Jara 4 Jul 2008 (25)", author: "Producer", license: "CC BY-SA 3.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/3.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Souk_Jara_4_Jul_2008_(25).JPG")!),
    PhotoCredit(title: "Stone bridge in Vadi Rum desert", author: "Martin Georg Otto", license: "CC BY-SA 4.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by-sa/4.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Stone_bridge_in_Vadi_Rum_desert.jpg")!),
    PhotoCredit(title: "Falafel balls", author: "yummyporky", license: "CC BY 2.0",
                licenseURL: URL(string: "https://creativecommons.org/licenses/by/2.0")!, sourceURL: URL(string: "https://commons.wikimedia.org/wiki/File:Falafel_balls.jpg")!)
  ]
}
