//
//  ContractFixtures.swift
//  DalilTests
//
//  Created by Muath Omarieh on 03/11/2026.
//

import Foundation

/// Real responses captured from the local server (`swift run App serve`, seeded) — one per DTO.
/// `ContractTests` decodes each with the app's DTOs, so a server change that breaks the wire
/// contract fails here. Re-capture after changing docs/API.md.
nonisolated enum ContractFixtures {
  /// `AuthResponseDTO`
  static let authResponse = Data(##"""
{
 "accessToken": "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJleHAiOjE3OTM3MjIzMTguMzY5NDEzOSwic3ViIjoiYjc4ZWUzNDItMzg4Yy00ZDE3LTkyMzMtZTM5MDY4NmNiMTNlIiwidHlwIjoiYWNjZXNzIiwicm9sZSI6InRyYXZlbGVyIiwiaWF0IjoxNzkzNzIxNDE4LjM2OTQxMzl9.s3AP4Wk9yTV2yL70HrF_SxXpiv2OaOrCliB890_jR8w",
 "refreshToken": "1b3y3F363CF7MSHNSwy42dMmvbJcEYjAUF1P-ZSOGas",
 "expiresIn": 900,
 "user": {
  "email": "contract-639f7e3d@example.com",
  "createdAt": "2026-11-03T15:56:58Z",
  "updatedAt": "2026-11-03T15:56:58Z",
  "id": "b78ee342-388c-4d17-9233-e390686cb13e",
  "userType": "Traveler",
  "displayName": "Contract",
  "bio": "",
  "settings": {
   "emailNotifications": true,
   "language": "en",
   "pushNotifications": true,
   "locationSharing": true,
   "isDarkTheme": true,
   "notificationsEnabled": true
  },
  "stats": {
   "level": 1,
   "nextLevelXP": 200,
   "currentXP": 0,
   "stampsCollected": 0,
   "currentTitle": "Beginner Explorer",
   "placesVisited": 0
  }
 }
}
"""##.utf8)

  /// `UserDTO`
  static let user = Data(##"""
{
 "email": "contract-639f7e3d@example.com",
 "createdAt": "2026-11-03T15:56:58Z",
 "updatedAt": "2026-11-03T15:56:58Z",
 "id": "b78ee342-388c-4d17-9233-e390686cb13e",
 "userType": "Traveler",
 "displayName": "Contract",
 "bio": "",
 "settings": {
  "pushNotifications": true,
  "emailNotifications": true,
  "language": "en",
  "notificationsEnabled": true,
  "locationSharing": true,
  "isDarkTheme": true
 },
 "stats": {
  "currentXP": 0,
  "currentTitle": "Beginner Explorer",
  "placesVisited": 0,
  "stampsCollected": 0,
  "nextLevelXP": 200,
  "level": 1
 }
}
"""##.utf8)

  /// `PageDTO<PlaceDTO>`
  static let placesPage = Data(##"""
{
 "items": [
  {
   "category": "natural",
   "pricing": 0,
   "name": "Dead Sea",
   "updatedAt": "2026-11-03T15:45:27Z",
   "images": [
    "DeadSea"
   ],
   "description": "A salt lake 430 m below sea level, famous for effortless floating.",
   "reviewCount": 9100,
   "location": {
    "city": "Dead Sea",
    "latitude": 31.559,
    "longitude": 35.4732,
    "address": "Sweimeh"
   },
   "id": "0e721471-a968-46b2-a4fc-07147a85dc40",
   "openingHours": {
    "saturday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "monday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "thursday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "sunday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "friday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "tuesday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "wednesday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    }
   },
   "accessibility": true,
   "createdAt": "2026-11-03T14:15:23Z",
   "rating": 4.6,
   "keyFacts": [
    "430 m below sea level",
    "Nearly 10× saltier than the ocean"
   ],
   "subtitle": "The Lowest Point on Earth"
  },
  {
   "category": "historical",
   "pricing": 0,
   "name": "The Siq",
   "updatedAt": "2026-11-03T15:45:27Z",
   "images": [
    "Siq"
   ],
   "description": "A narrow 1.2 km gorge that leads to Al-Khazneh, the Treasury.",
   "reviewCount": 8400,
   "location": {
    "city": "Petra",
    "latitude": 30.3222,
    "longitude": 35.4519,
    "address": "Wadi Musa"
   },
   "id": "76211455-2af2-49f2-9746-a182d3b15831",
   "openingHours": {
    "saturday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "monday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "thursday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "sunday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "friday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "tuesday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    },
    "wednesday": {
     "closeTime": "18:00",
     "isOpen": true,
     "openTime": "06:00"
    }
   },
   "accessibility": false,
   "createdAt": "2026-11-03T14:15:23Z",
   "rating": 4.7,
   "keyFacts": [
    "1.2 km long",
    "Walls up to 80 m high"
   ],
   "subtitle": "Gateway to Petra"
  }
 ],
 "nextCursor": "eyJpZCI6Ijc2MjExNDU1LTJBRjItNDlGMi05NzQ2LUExODJEM0IxNTgzMSIsInQiOjE3OTM3MTUzMjMwMzAzNzN9"
}
"""##.utf8)

  /// `PlaceDTO`
  static let place = Data(##"""
{
 "subtitle": "The Rose City",
 "pricing": 50,
 "name": "Petra",
 "updatedAt": "2026-11-03T15:45:27Z",
 "reviewCount": 12000,
 "location": {
  "longitude": 35.4444,
  "address": "Wadi Musa",
  "city": "Petra",
  "latitude": 30.3285
 },
 "id": "7782cc42-6029-4891-99a4-ae9b14eebc34",
 "description": "An ancient Nabataean city carved into rose-coloured sandstone cliffs in southern Jordan.",
 "images": [
  "petra5",
  "gate_for_petra",
  "petra6"
 ],
 "openingHours": {
  "tuesday": {
   "isOpen": true,
   "openTime": "06:00",
   "closeTime": "18:00"
  },
  "thursday": {
   "isOpen": true,
   "openTime": "06:00",
   "closeTime": "18:00"
  },
  "wednesday": {
   "isOpen": true,
   "openTime": "06:00",
   "closeTime": "18:00"
  },
  "monday": {
   "isOpen": true,
   "openTime": "06:00",
   "closeTime": "18:00"
  },
  "sunday": {
   "isOpen": true,
   "openTime": "06:00",
   "closeTime": "18:00"
  },
  "saturday": {
   "isOpen": true,
   "openTime": "06:00",
   "closeTime": "18:00"
  },
  "friday": {
   "isOpen": true,
   "openTime": "06:00",
   "closeTime": "18:00"
  }
 },
 "accessibility": false,
 "createdAt": "2026-11-03T14:15:23Z",
 "rating": 4.8,
 "keyFacts": [
  "Built in the 5th century BCE",
  "UNESCO World Heritage Site",
  "One of the New 7 Wonders"
 ],
 "category": "historical"
}
"""##.utf8)

  /// `[PlaceDTO]`
  static let trendingPlaces = Data(##"""
[
 {
  "subtitle": "The Rose City",
  "pricing": 50,
  "name": "Petra",
  "updatedAt": "2026-11-03T15:45:27Z",
  "reviewCount": 12000,
  "location": {
   "latitude": 30.3285,
   "address": "Wadi Musa",
   "longitude": 35.4444,
   "city": "Petra"
  },
  "id": "7782cc42-6029-4891-99a4-ae9b14eebc34",
  "description": "An ancient Nabataean city carved into rose-coloured sandstone cliffs in southern Jordan.",
  "images": [
   "petra5",
   "gate_for_petra",
   "petra6"
  ],
  "openingHours": {
   "tuesday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "thursday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "wednesday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "monday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "sunday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "saturday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "friday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   }
  },
  "accessibility": false,
  "createdAt": "2026-11-03T14:15:23Z",
  "rating": 4.8,
  "keyFacts": [
   "Built in the 5th century BCE",
   "UNESCO World Heritage Site",
   "One of the New 7 Wonders"
  ],
  "category": "historical"
 },
 {
  "subtitle": "The Lowest Point on Earth",
  "pricing": 0,
  "name": "Dead Sea",
  "updatedAt": "2026-11-03T15:45:27Z",
  "reviewCount": 9100,
  "location": {
   "latitude": 31.559,
   "address": "Sweimeh",
   "longitude": 35.4732,
   "city": "Dead Sea"
  },
  "id": "0e721471-a968-46b2-a4fc-07147a85dc40",
  "description": "A salt lake 430 m below sea level, famous for effortless floating.",
  "images": [
   "DeadSea"
  ],
  "openingHours": {
   "tuesday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "thursday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "wednesday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "monday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "sunday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "saturday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   },
   "friday": {
    "closeTime": "18:00",
    "isOpen": true,
    "openTime": "06:00"
   }
  },
  "accessibility": true,
  "createdAt": "2026-11-03T14:15:23Z",
  "rating": 4.6,
  "keyFacts": [
   "430 m below sea level",
   "Nearly 10× saltier than the ocean"
  ],
  "category": "natural"
 }
]
"""##.utf8)

  /// `ARExperienceDTO`
  static let arExperience = Data(##"""
{
 "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
 "subtitle": "The Treasury of Petra",
 "initialSize": 0.35,
 "modelSource": {
  "type": "placeholder"
 },
 "id": "68b12c1a-98d0-43bc-b3de-f81bf53c0cca",
 "title": "Al-Khazneh"
}
"""##.utf8)

  /// `[AchievementDTO]`
  static let achievements = Data(##"""
[
 {
  "rarity": "common",
  "description": "Visit Ajloun Castle.",
  "imageURL": "",
  "xpReward": 100,
  "id": "4494d7f1-bac4-499a-ab7b-5dacdc825b35",
  "title": "Ajloun Castle"
 },
 {
  "rarity": "common",
  "description": "Visit Amman Citadel.",
  "imageURL": "",
  "xpReward": 100,
  "id": "02a0614c-0ff6-4330-a1f4-e22165d75637",
  "title": "Amman Citadel"
 },
 {
  "rarity": "common",
  "description": "Visit Aqaba.",
  "imageURL": "",
  "xpReward": 100,
  "id": "acd4230e-5628-4c70-960a-bc22fcf38bfc",
  "title": "Aqaba"
 },
 {
  "rarity": "common",
  "description": "Visit Dana Biosphere Reserve.",
  "imageURL": "",
  "xpReward": 100,
  "id": "08a5ed11-e79c-4372-a949-c2d024de41e7",
  "title": "Dana Biosphere Reserve"
 },
 {
  "rarity": "common",
  "description": "Visit Dead Sea.",
  "imageURL": "",
  "xpReward": 100,
  "id": "81637600-a767-414c-9b59-72a9529fe42b",
  "title": "Dead Sea"
 },
 {
  "rarity": "common",
  "description": "Visit Jerash.",
  "imageURL": "",
  "xpReward": 100,
  "id": "8ab1496e-21c9-4e9b-859f-3068786aab96",
  "title": "Jerash"
 },
 {
  "rarity": "common",
  "description": "Visit Kerak Castle.",
  "imageURL": "",
  "xpReward": 100,
  "id": "2231f038-0256-47c3-bd94-e6b661432be2",
  "title": "Kerak Castle"
 },
 {
  "rarity": "common",
  "description": "Visit Madaba.",
  "imageURL": "",
  "xpReward": 100,
  "id": "111e278e-6848-4c16-a6d6-103a03528e36",
  "title": "Madaba"
 },
 {
  "rarity": "common",
  "description": "Visit Mount Nebo.",
  "imageURL": "",
  "xpReward": 100,
  "id": "393615be-8522-41ec-b43c-6241281ce892",
  "title": "Mount Nebo"
 },
 {
  "rarity": "common",
  "description": "Visit Petra.",
  "imageURL": "",
  "xpReward": 100,
  "id": "bba43d52-52aa-4e80-ae15-ba3bfa2bb7d3",
  "title": "Petra"
 },
 {
  "rarity": "common",
  "description": "Visit Umm Qais.",
  "imageURL": "",
  "xpReward": 100,
  "id": "af024f8d-b319-4278-ad31-9b7c52f178bf",
  "title": "Umm Qais"
 },
 {
  "rarity": "common",
  "description": "Visit Wadi Rum.",
  "imageURL": "",
  "xpReward": 100,
  "id": "88840df4-4f35-4fe6-952d-d4b33ab52076",
  "title": "Wadi Rum"
 }
]
"""##.utf8)

  /// `UserSummaryDTO`
  static let userSummary = Data(##"""
{
 "displayName": "Contract",
 "id": "b78ee342-388c-4d17-9233-e390686cb13e",
 "level": 1
}
"""##.utf8)

  /// `UploadTicketDTO`
  static let uploadTicket = Data(##"""
{
 "method": "PUT",
 "uploadURL": "http://localhost:8080/v1/uploads/local/post-7789b396-7436-4393-94f9-11e29cad719e.png?uid=b78ee342-388c-4d17-9233-e390686cb13e&exp=1793722318&sig=65820ee99d391b2c12382f4c6404eeec4d4a4e490f59890119b7de75d420da5f",
 "publicURL": "http://localhost:8080/media/post-7789b396-7436-4393-94f9-11e29cad719e.png",
 "headers": {
  "Content-Type": "image/png"
 }
}
"""##.utf8)

  /// `PostDTO`
  static let post = Data(##"""
{
 "author": {
  "id": "b78ee342-388c-4d17-9233-e390686cb13e",
  "displayName": "Contract",
  "level": 1
 },
 "likesCount": 0,
 "category": "food",
 "hashtags": [
  "contract"
 ],
 "id": "c2c5c04a-a4ff-4579-9664-dab1bd7d41c8",
 "placeName": "Petra",
 "updatedAt": "2026-11-03T15:56:58Z",
 "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
 "imageURLs": [
  "http://localhost:8080/media/post-7789b396-7436-4393-94f9-11e29cad719e.png"
 ],
 "text": "Contract #test",
 "createdAt": "2026-11-03T15:56:58Z",
 "likedByMe": false
}
"""##.utf8)

  /// `LikeResponseDTO`
  static let likeResponse = Data(##"""
{
 "likedByMe": true,
 "likesCount": 1
}
"""##.utf8)

  /// `PageDTO<PostDTO>`
  static let postsPage = Data(##"""
{
 "items": [
  {
   "author": {
    "displayName": "Contract",
    "level": 1,
    "id": "b78ee342-388c-4d17-9233-e390686cb13e"
   },
   "likesCount": 1,
   "category": "food",
   "hashtags": [
    "contract"
   ],
   "id": "c2c5c04a-a4ff-4579-9664-dab1bd7d41c8",
   "placeName": "Petra",
   "updatedAt": "2026-11-03T15:56:58Z",
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "imageURLs": [
    "http://localhost:8080/media/post-7789b396-7436-4393-94f9-11e29cad719e.png"
   ],
   "text": "Contract #test",
   "createdAt": "2026-11-03T15:56:58Z",
   "likedByMe": true
  },
  {
   "likedByMe": false,
   "likesCount": 0,
   "id": "5363dd13-8364-4510-a219-c56cd05ec169",
   "placeName": "Petra",
   "text": "Walked the Siq before the crowds arrived — Al-Khazneh glowing pink at 6am is unreal.",
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "updatedAt": "2026-11-03T14:15:23Z",
   "hashtags": [
    "Petra",
    "Jordan"
   ],
   "title": "Sunrise at the Treasury",
   "author": {
    "displayName": "Demo Traveler",
    "level": 1,
    "id": "f34a1987-0eb4-4543-bb1c-cfac03f76455"
   },
   "category": "historical",
   "location": "Petra, Jordan",
   "imageURLs": [],
   "createdAt": "2026-11-03T14:15:23Z"
  }
 ]
}
"""##.utf8)

  /// `StoreHomeDTO`
  static let storeHome = Data(##"""
{
 "experiences": [
  {
   "kind": "experience",
   "rating": 4.7,
   "priceMinor": 30000,
   "description": "Candle-lit Siq walk to the Treasury with a Bedouin storyteller.",
   "city": "Petra",
   "id": "0b6a1ffa-df71-4c17-bdee-05db5707093e",
   "reviewCount": 120,
   "category": "tours",
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "imageURLs": [
    "Siq",
    "gate_for_petra"
   ],
   "seller": {
    "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "isVerified": true,
    "logoURL": "Siq",
    "storeName": "Wadi Rum Camp & Tours"
   },
   "isActive": true,
   "createdAt": "2026-11-03T14:52:14Z",
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Petra by Night Guided Walk"
  },
  {
   "kind": "experience",
   "reviewCount": 77,
   "priceMinor": 35000,
   "description": "Two hours by camel to the best sunset ridge in the valley.",
   "city": "Wadi Rum",
   "id": "aba74d90-7034-41d8-b677-fa6e99d1f48b",
   "rating": 4.6,
   "category": "tours",
   "seller": {
    "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "isVerified": true,
    "logoURL": "Siq",
    "storeName": "Wadi Rum Camp & Tours"
   },
   "imageURLs": [
    "Siq"
   ],
   "isActive": true,
   "createdAt": "2026-11-03T14:52:14Z",
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Sunset Camel Trek"
  },
  {
   "kind": "experience",
   "reviewCount": 155,
   "priceMinor": 120000,
   "description": "Zarb dinner cooked in the sand, fire-side music and a desert tent.",
   "city": "Wadi Rum",
   "id": "8f1540e2-5911-4234-9168-af8d599ee414",
   "rating": 4.9,
   "category": "tours",
   "seller": {
    "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "isVerified": true,
    "logoURL": "Siq",
    "storeName": "Wadi Rum Camp & Tours"
   },
   "imageURLs": [
    "petra5"
   ],
   "isActive": true,
   "createdAt": "2026-11-03T14:52:14Z",
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Bedouin Camp Overnight"
  },
  {
   "kind": "experience",
   "category": "tours",
   "city": "Wadi Rum",
   "reviewCount": 190,
   "imageURLs": [
    "Siq",
    "petra5"
   ],
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:14Z",
   "title": "Full-Day Jeep Tour",
   "description": "Lawrence's Spring, Khazali Canyon and the red dunes, lunch included.",
   "currency": "JOD",
   "seller": {
    "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "isVerified": true,
    "logoURL": "Siq",
    "storeName": "Wadi Rum Camp & Tours"
   },
   "id": "059a76bc-a2e7-4d70-b03a-93a28f557860",
   "priceMinor": 85000,
   "isActive": true,
   "rating": 4.8,
   "updatedAt": "2026-11-03T15:45:27Z"
  },
  {
   "kind": "experience",
   "category": "tours",
   "placeId": "0e721471-a968-46b2-a4fc-07147a85dc40",
   "city": "Dead Sea",
   "imageURLs": [
    "DeadSea"
   ],
   "reviewCount": 35,
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:14Z",
   "title": "Float & Mud Spa Morning",
   "description": "Private beach access, guided mud ritual and a fresh-water shower.",
   "currency": "JOD",
   "seller": {
    "id": "aed71560-686e-483b-9da6-7bcfd80c73b5",
    "isVerified": false,
    "logoURL": "DeadSea",
    "storeName": "Dead Sea Cosmetics Co-op"
   },
   "id": "89c1090d-e56b-45ff-8017-230d37c0ab60",
   "priceMinor": 40000,
   "isActive": true,
   "rating": 4.4,
   "updatedAt": "2026-11-03T15:45:27Z"
  },
  {
   "kind": "experience",
   "category": "workshops",
   "city": "Madaba",
   "reviewCount": 52,
   "imageURLs": [
    "gate_for_petra",
    "petra6"
   ],
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:13Z",
   "title": "Mosaic-Making Workshop",
   "description": "Three hours in the studio — leave with your own 15 cm mosaic.",
   "currency": "JOD",
   "seller": {
    "id": "5c042fc9-afeb-4953-b1e1-410c30e43187",
    "isVerified": true,
    "logoURL": "gate_for_petra",
    "storeName": "Madaba Mosaic Studio"
   },
   "id": "a8a615eb-e0e6-4052-be4b-3370e265d8e0",
   "priceMinor": 30000,
   "isActive": true,
   "rating": 4.8,
   "updatedAt": "2026-11-03T15:45:27Z"
  },
  {
   "kind": "experience",
   "category": "workshops",
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "city": "Petra",
   "imageURLs": [
    "petra6",
    "Siq"
   ],
   "reviewCount": 88,
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:13Z",
   "title": "Silversmithing Workshop (2 h)",
   "description": "Make your own silver charm with our master silversmith. Tea included.",
   "currency": "JOD",
   "seller": {
    "id": "db43f9ba-d2de-414a-9006-611fe001458a",
    "isVerified": true,
    "logoURL": "petra6",
    "storeName": "Wadi Musa Silver Workshop"
   },
   "id": "dd0c10fc-d1ba-4d2f-8aeb-253033bc254a",
   "priceMinor": 45000,
   "isActive": true,
   "rating": 4.9,
   "updatedAt": "2026-11-03T15:45:27Z"
  }
 ],
 "souvenirs": [
  {
   "stock": 20,
   "kind": "physical",
   "category": "souvenirs",
   "city": "Wadi Rum",
   "imageURLs": [
    "petra6"
   ],
   "reviewCount": 41,
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:14Z",
   "title": "Bedouin Coffee Set",
   "description": "Brass dallah and four finjan cups, with cardamom coffee.",
   "currency": "JOD",
   "seller": {
    "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "isVerified": true,
    "logoURL": "Siq",
    "storeName": "Wadi Rum Camp & Tours"
   },
   "id": "2cb24a3a-821d-453c-b8fc-ba016dc1d440",
   "priceMinor": 18000,
   "isActive": true,
   "rating": 4.5,
   "updatedAt": "2026-11-03T15:45:27Z"
  },
  {
   "stock": 25,
   "kind": "physical",
   "category": "souvenirs",
   "city": "Dead Sea",
   "imageURLs": [
    "DeadSea"
   ],
   "reviewCount": 58,
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:14Z",
   "title": "Dead Sea Gift Box",
   "description": "Mud mask, salt scrub and olive-oil soap in a hand-woven box.",
   "currency": "JOD",
   "seller": {
    "id": "aed71560-686e-483b-9da6-7bcfd80c73b5",
    "isVerified": false,
    "logoURL": "DeadSea",
    "storeName": "Dead Sea Cosmetics Co-op"
   },
   "id": "5d9e1e75-67f5-483a-814d-6f419c7db5c3",
   "priceMinor": 24000,
   "isActive": true,
   "rating": 4.7,
   "updatedAt": "2026-11-03T15:45:27Z"
  },
  {
   "stock": 40,
   "kind": "physical",
   "category": "souvenirs",
   "city": "Madaba",
   "imageURLs": [
    "petra5"
   ],
   "reviewCount": 73,
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:13Z",
   "title": "Madaba Map Coaster Set",
   "description": "Four stone coasters featuring details of the 6th-century Madaba Map.",
   "currency": "JOD",
   "seller": {
    "id": "5c042fc9-afeb-4953-b1e1-410c30e43187",
    "isVerified": true,
    "logoURL": "gate_for_petra",
    "storeName": "Madaba Mosaic Studio"
   },
   "id": "82ded75a-8e11-4588-abaa-177fa84aae58",
   "priceMinor": 12000,
   "isActive": true,
   "rating": 4.5,
   "updatedAt": "2026-11-03T15:45:27Z"
  },
  {
   "stock": 5,
   "kind": "physical",
   "category": "crafts",
   "city": "Madaba",
   "imageURLs": [
    "gate_for_petra"
   ],
   "reviewCount": 44,
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:13Z",
   "title": "Tree of Life Mosaic (30 cm)",
   "description": "Hand-set natural stone mosaic, framed and ready to hang.",
   "currency": "JOD",
   "seller": {
    "id": "5c042fc9-afeb-4953-b1e1-410c30e43187",
    "isVerified": true,
    "logoURL": "gate_for_petra",
    "storeName": "Madaba Mosaic Studio"
   },
   "id": "551ce075-24f9-4a9f-997a-3ba3c050d3d8",
   "priceMinor": 65000,
   "isActive": true,
   "rating": 4.9,
   "updatedAt": "2026-11-03T15:45:27Z"
  },
  {
   "stock": 15,
   "kind": "physical",
   "category": "crafts",
   "city": "Petra",
   "imageURLs": [
    "petra5"
   ],
   "reviewCount": 27,
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:13Z",
   "title": "Silver Filigree Earrings",
   "description": "Delicate Bedouin-style filigree, sterling silver.",
   "currency": "JOD",
   "seller": {
    "id": "db43f9ba-d2de-414a-9006-611fe001458a",
    "isVerified": true,
    "logoURL": "petra6",
    "storeName": "Wadi Musa Silver Workshop"
   },
   "id": "f7d5590a-180d-4301-a617-58a52add43ea",
   "priceMinor": 22000,
   "isActive": true,
   "rating": 4.6,
   "updatedAt": "2026-11-03T15:45:27Z"
  },
  {
   "stock": 8,
   "kind": "physical",
   "category": "crafts",
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "city": "Petra",
   "imageURLs": [
    "gate_for_petra"
   ],
   "reviewCount": 38,
   "isOwned": false,
   "createdAt": "2026-11-03T14:52:13Z",
   "title": "Treasury Façade Ring",
   "description": "Hand-engraved silver ring showing the façade of Al-Khazneh.",
   "currency": "JOD",
   "seller": {
    "id": "db43f9ba-d2de-414a-9006-611fe001458a",
    "isVerified": true,
    "logoURL": "petra6",
    "storeName": "Wadi Musa Silver Workshop"
   },
   "id": "6d65d2a1-3f84-4faf-89da-a0a741ade3b1",
   "priceMinor": 28000,
   "isActive": true,
   "rating": 4.7,
   "updatedAt": "2026-11-03T15:45:27Z"
  },
  {
   "seller": {
    "id": "db43f9ba-d2de-414a-9006-611fe001458a",
    "isVerified": true,
    "logoURL": "petra6",
    "storeName": "Wadi Musa Silver Workshop"
   },
   "priceMinor": 35000,
   "title": "Nabataean Sun Pendant",
   "isActive": true,
   "category": "souvenirs",
   "createdAt": "2026-11-03T14:52:13Z",
   "rating": 4.9,
   "city": "Petra",
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "reviewCount": 61,
   "kind": "physical",
   "currency": "JOD",
   "imageURLs": [
    "petra6"
   ],
   "isOwned": false,
   "updatedAt": "2026-11-03T15:45:27Z",
   "description": "Sterling silver pendant inspired by Nabataean sun motifs, 2.5 cm.",
   "stock": 11,
   "id": "7260a1fe-2e7c-4546-8285-e6d75dbafe87"
  }
 ],
 "digital": [
  {
   "kind": "digital",
   "reviewCount": 0,
   "appStoreProductId": "com.dalil.cosmetic.frame.golden",
   "description": "A golden Nabataean frame for your Dalil profile picture.",
   "id": "1ebaee36-7dfb-4227-be5e-5fa27cf9ab2a",
   "priceMinor": 990,
   "rating": 0,
   "category": "cosmetics",
   "createdAt": "2026-11-03T14:52:13Z",
   "isActive": true,
   "imageURLs": [
    "gate_for_petra"
   ],
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Golden Profile Frame"
  },
  {
   "kind": "digital",
   "reviewCount": 0,
   "appStoreProductId": "com.dalil.guide.wadirum.nightsky",
   "description": "Point your phone at the desert sky to name the stars the Bedouin have navigated by for centuries.",
   "city": "Wadi Rum",
   "id": "9a3e7c51-6d2f-4b8a-8e15-7f0b3c9d2a64",
   "priceMinor": 1490,
   "category": "guides",
   "rating": 0,
   "imageURLs": [
    "Siq"
   ],
   "isActive": true,
   "createdAt": "2026-11-03T15:45:27Z",
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Wadi Rum Night Sky Guide"
  },
  {
   "kind": "digital",
   "reviewCount": 0,
   "appStoreProductId": "com.dalil.guide.amman.food",
   "description": "40 hand-picked spots from Rainbow Street falafel to downtown knafeh, with offline maps.",
   "city": "Amman",
   "id": "f4d92de1-91be-4d80-800a-dc27a70a1987",
   "priceMinor": 1990,
   "category": "guides",
   "rating": 0,
   "imageURLs": [
    "petra6"
   ],
   "isActive": true,
   "createdAt": "2026-11-03T14:52:13Z",
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Amman Food Guide"
  },
  {
   "kind": "digital",
   "reviewCount": 0,
   "appStoreProductId": "com.dalil.ar.jerash.premium",
   "description": "Chariots race in the Hippodrome and traders fill the Oval Plaza, overlaid on the ruins in front of you.",
   "city": "Jerash",
   "id": "c5f0a2e4-3b8d-4f61-9a7e-2d4c6b8e1f03",
   "priceMinor": 2490,
   "category": "arTours",
   "rating": 0,
   "imageURLs": [
    "gate_for_petra"
   ],
   "isActive": true,
   "createdAt": "2026-11-03T15:45:27Z",
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Jerash Time Travel AR"
  },
  {
   "kind": "digital",
   "rating": 0,
   "appStoreProductId": "com.dalil.ar.petra.premium",
   "description": "Unlock every AR reconstruction along the Siq and at Al-Khazneh, with narrated history.",
   "city": "Petra",
   "id": "3eb95b0b-dedb-444b-847a-3325900134d0",
   "priceMinor": 2990,
   "category": "arTours",
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "imageURLs": [
    "petra5",
    "gate_for_petra"
   ],
   "reviewCount": 0,
   "isActive": true,
   "createdAt": "2026-11-03T14:52:13Z",
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Petra Premium AR Tour"
  },
  {
   "kind": "digital",
   "reviewCount": 0,
   "appStoreProductId": "com.dalil.pro.monthly",
   "description": "Auto-renewing monthly subscription: all premium AR tours and city guides while subscribed.",
   "id": "fa2d344f-72aa-4e7a-b1c7-58afbb19c77b",
   "priceMinor": 3990,
   "rating": 0,
   "category": "subscription",
   "createdAt": "2026-11-03T14:52:13Z",
   "isActive": true,
   "imageURLs": [
    "augmented-reality"
   ],
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Dalil Pro (Monthly)"
  }
 ],
 "topSellers": [
  {
   "coverURL": "petra5",
   "city": "Wadi Rum",
   "storeName": "Wadi Rum Camp & Tours",
   "reviewCount": 410,
   "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
   "logoURL": "Siq",
   "isVerified": true,
   "productCount": 5,
   "rating": 4.7,
   "userId": "f55a4aba-2377-48ab-be1e-63136d5ceb02",
   "bio": "Zalabia Bedouin guides. Jeep tours, camel treks and nights under the desert stars.",
   "createdAt": "2026-11-03T14:52:14Z"
  },
  {
   "coverURL": "DeadSea",
   "city": "Dead Sea",
   "storeName": "Dead Sea Cosmetics Co-op",
   "reviewCount": 320,
   "id": "aed71560-686e-483b-9da6-7bcfd80c73b5",
   "logoURL": "DeadSea",
   "isVerified": false,
   "productCount": 4,
   "rating": 4.6,
   "userId": "372e4eab-f7ab-4c0d-bfff-28521ec97293",
   "bio": "A women-led co-operative from Sweimeh making mineral skincare with Dead Sea mud and salt.",
   "createdAt": "2026-11-03T14:52:13Z"
  },
  {
   "coverURL": "petra5",
   "city": "Petra",
   "storeName": "Wadi Musa Silver Workshop",
   "reviewCount": 214,
   "id": "db43f9ba-d2de-414a-9006-611fe001458a",
   "logoURL": "petra6",
   "isVerified": true,
   "productCount": 4,
   "rating": 4.8,
   "userId": "72f30de2-0334-4d62-953d-1a9a17475572",
   "bio": "Family silversmiths at the gate of Petra since 1987. Every piece is hand-made in Wadi Musa.",
   "createdAt": "2026-11-03T14:52:13Z"
  },
  {
   "coverURL": "petra5",
   "city": "Madaba",
   "storeName": "Madaba Mosaic Studio",
   "reviewCount": 180,
   "id": "5c042fc9-afeb-4953-b1e1-410c30e43187",
   "logoURL": "gate_for_petra",
   "isVerified": true,
   "productCount": 3,
   "rating": 4.9,
   "userId": "633fd6ae-fcbc-4552-bf49-8dd6fcbc3b32",
   "bio": "Mosaic artisans from the City of Mosaics, keeping the Byzantine craft alive stone by stone.",
   "createdAt": "2026-11-03T14:52:13Z"
  }
 ],
 "featured": [
  {
   "reviewCount": 190,
   "city": "Wadi Rum",
   "id": "059a76bc-a2e7-4d70-b03a-93a28f557860",
   "currency": "JOD",
   "isActive": true,
   "description": "Lawrence's Spring, Khazali Canyon and the red dunes, lunch included.",
   "updatedAt": "2026-11-03T15:45:27Z",
   "title": "Full-Day Jeep Tour",
   "kind": "experience",
   "isOwned": false,
   "rating": 4.8,
   "seller": {
    "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "isVerified": true,
    "logoURL": "Siq",
    "storeName": "Wadi Rum Camp & Tours"
   },
   "category": "tours",
   "imageURLs": [
    "Siq",
    "petra5"
   ],
   "priceMinor": 85000,
   "createdAt": "2026-11-03T14:52:14Z"
  },
  {
   "reviewCount": 155,
   "city": "Wadi Rum",
   "id": "8f1540e2-5911-4234-9168-af8d599ee414",
   "currency": "JOD",
   "isActive": true,
   "description": "Zarb dinner cooked in the sand, fire-side music and a desert tent.",
   "updatedAt": "2026-11-03T15:45:27Z",
   "title": "Bedouin Camp Overnight",
   "kind": "experience",
   "isOwned": false,
   "rating": 4.9,
   "seller": {
    "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "isVerified": true,
    "logoURL": "Siq",
    "storeName": "Wadi Rum Camp & Tours"
   },
   "category": "tours",
   "imageURLs": [
    "petra5"
   ],
   "priceMinor": 120000,
   "createdAt": "2026-11-03T14:52:14Z"
  },
  {
   "city": "Dead Sea",
   "id": "e032cee8-7b17-4bdf-bada-ffa67dcc0206",
   "currency": "JOD",
   "reviewCount": 140,
   "isActive": true,
   "placeId": "0e721471-a968-46b2-a4fc-07147a85dc40",
   "stock": 100,
   "description": "Pure black mineral mud, nothing added.",
   "updatedAt": "2026-11-03T15:45:27Z",
   "title": "Dead Sea Mud Mask (250 g)",
   "kind": "physical",
   "isOwned": false,
   "rating": 4.6,
   "seller": {
    "id": "aed71560-686e-483b-9da6-7bcfd80c73b5",
    "isVerified": false,
    "logoURL": "DeadSea",
    "storeName": "Dead Sea Cosmetics Co-op"
   },
   "category": "cosmetics",
   "imageURLs": [
    "DeadSea"
   ],
   "priceMinor": 8500,
   "createdAt": "2026-11-03T14:52:13Z"
  },
  {
   "city": "Petra",
   "id": "0b6a1ffa-df71-4c17-bdee-05db5707093e",
   "currency": "JOD",
   "reviewCount": 120,
   "isActive": true,
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "description": "Candle-lit Siq walk to the Treasury with a Bedouin storyteller.",
   "updatedAt": "2026-11-03T15:45:27Z",
   "title": "Petra by Night Guided Walk",
   "kind": "experience",
   "isOwned": false,
   "rating": 4.7,
   "seller": {
    "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "isVerified": true,
    "logoURL": "Siq",
    "storeName": "Wadi Rum Camp & Tours"
   },
   "category": "tours",
   "imageURLs": [
    "Siq",
    "gate_for_petra"
   ],
   "priceMinor": 30000,
   "createdAt": "2026-11-03T14:52:14Z"
  },
  {
   "city": "Dead Sea",
   "id": "8f69803e-c473-47f7-8275-eae0f665700f",
   "currency": "JOD",
   "reviewCount": 96,
   "isActive": true,
   "placeId": "0e721471-a968-46b2-a4fc-07147a85dc40",
   "stock": 80,
   "description": "Dead Sea salt with olive oil and lavender, 300 g.",
   "updatedAt": "2026-11-03T15:45:27Z",
   "title": "Mineral Salt Scrub",
   "kind": "physical",
   "isOwned": false,
   "rating": 4.5,
   "seller": {
    "id": "aed71560-686e-483b-9da6-7bcfd80c73b5",
    "isVerified": false,
    "logoURL": "DeadSea",
    "storeName": "Dead Sea Cosmetics Co-op"
   },
   "category": "cosmetics",
   "imageURLs": [
    "DeadSea"
   ],
   "priceMinor": 9500,
   "createdAt": "2026-11-03T14:52:14Z"
  },
  {
   "city": "Petra",
   "id": "dd0c10fc-d1ba-4d2f-8aeb-253033bc254a",
   "currency": "JOD",
   "reviewCount": 88,
   "isActive": true,
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "description": "Make your own silver charm with our master silversmith. Tea included.",
   "updatedAt": "2026-11-03T15:45:27Z",
   "title": "Silversmithing Workshop (2 h)",
   "kind": "experience",
   "isOwned": false,
   "rating": 4.9,
   "seller": {
    "id": "db43f9ba-d2de-414a-9006-611fe001458a",
    "isVerified": true,
    "logoURL": "petra6",
    "storeName": "Wadi Musa Silver Workshop"
   },
   "category": "workshops",
   "imageURLs": [
    "petra6",
    "Siq"
   ],
   "priceMinor": 45000,
   "createdAt": "2026-11-03T14:52:13Z"
  },
  {
   "reviewCount": 77,
   "city": "Wadi Rum",
   "id": "aba74d90-7034-41d8-b677-fa6e99d1f48b",
   "currency": "JOD",
   "isActive": true,
   "description": "Two hours by camel to the best sunset ridge in the valley.",
   "updatedAt": "2026-11-03T15:45:27Z",
   "title": "Sunset Camel Trek",
   "kind": "experience",
   "isOwned": false,
   "rating": 4.6,
   "seller": {
    "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "isVerified": true,
    "logoURL": "Siq",
    "storeName": "Wadi Rum Camp & Tours"
   },
   "category": "tours",
   "imageURLs": [
    "Siq"
   ],
   "priceMinor": 35000,
   "createdAt": "2026-11-03T14:52:14Z"
  },
  {
   "city": "Madaba",
   "id": "82ded75a-8e11-4588-abaa-177fa84aae58",
   "currency": "JOD",
   "reviewCount": 73,
   "isActive": true,
   "description": "Four stone coasters featuring details of the 6th-century Madaba Map.",
   "stock": 40,
   "updatedAt": "2026-11-03T15:45:27Z",
   "title": "Madaba Map Coaster Set",
   "kind": "physical",
   "isOwned": false,
   "rating": 4.5,
   "seller": {
    "id": "5c042fc9-afeb-4953-b1e1-410c30e43187",
    "isVerified": true,
    "logoURL": "gate_for_petra",
    "storeName": "Madaba Mosaic Studio"
   },
   "category": "souvenirs",
   "imageURLs": [
    "petra5"
   ],
   "priceMinor": 12000,
   "createdAt": "2026-11-03T14:52:13Z"
  },
  {
   "city": "Petra",
   "id": "7260a1fe-2e7c-4546-8285-e6d75dbafe87",
   "currency": "JOD",
   "reviewCount": 61,
   "isActive": true,
   "placeId": "7782cc42-6029-4891-99a4-ae9b14eebc34",
   "stock": 11,
   "description": "Sterling silver pendant inspired by Nabataean sun motifs, 2.5 cm.",
   "updatedAt": "2026-11-03T15:45:27Z",
   "title": "Nabataean Sun Pendant",
   "kind": "physical",
   "isOwned": false,
   "rating": 4.9,
   "seller": {
    "id": "db43f9ba-d2de-414a-9006-611fe001458a",
    "isVerified": true,
    "logoURL": "petra6",
    "storeName": "Wadi Musa Silver Workshop"
   },
   "category": "souvenirs",
   "imageURLs": [
    "petra6"
   ],
   "priceMinor": 35000,
   "createdAt": "2026-11-03T14:52:13Z"
  },
  {
   "kind": "physical",
   "rating": 4.7,
   "priceMinor": 24000,
   "description": "Mud mask, salt scrub and olive-oil soap in a hand-woven box.",
   "city": "Dead Sea",
   "id": "5d9e1e75-67f5-483a-814d-6f419c7db5c3",
   "stock": 25,
   "category": "souvenirs",
   "seller": {
    "id": "aed71560-686e-483b-9da6-7bcfd80c73b5",
    "isVerified": false,
    "logoURL": "DeadSea",
    "storeName": "Dead Sea Cosmetics Co-op"
   },
   "imageURLs": [
    "DeadSea"
   ],
   "reviewCount": 58,
   "isActive": true,
   "createdAt": "2026-11-03T14:52:14Z",
   "updatedAt": "2026-11-03T15:45:27Z",
   "currency": "JOD",
   "isOwned": false,
   "title": "Dead Sea Gift Box"
  }
 ]
}
"""##.utf8)

  /// `PageDTO<ProductDTO>`
  static let productsPage = Data(##"""
{
 "items": [
  {
   "title": "Golden Profile Frame",
   "kind": "digital",
   "currency": "JOD",
   "updatedAt": "2026-11-03T15:45:27Z",
   "reviewCount": 0,
   "id": "1ebaee36-7dfb-4227-be5e-5fa27cf9ab2a",
   "description": "A golden Nabataean frame for your Dalil profile picture.",
   "isOwned": false,
   "appStoreProductId": "com.dalil.cosmetic.frame.golden",
   "priceMinor": 990,
   "createdAt": "2026-11-03T14:52:13Z",
   "imageURLs": [
    "gate_for_petra"
   ],
   "rating": 0,
   "isActive": true,
   "category": "cosmetics"
  },
  {
   "title": "Wadi Rum Night Sky Guide",
   "kind": "digital",
   "currency": "JOD",
   "updatedAt": "2026-11-03T15:45:27Z",
   "reviewCount": 0,
   "id": "9a3e7c51-6d2f-4b8a-8e15-7f0b3c9d2a64",
   "description": "Point your phone at the desert sky to name the stars the Bedouin have navigated by for centuries.",
   "city": "Wadi Rum",
   "isOwned": false,
   "appStoreProductId": "com.dalil.guide.wadirum.nightsky",
   "priceMinor": 1490,
   "createdAt": "2026-11-03T15:45:27Z",
   "imageURLs": [
    "Siq"
   ],
   "rating": 0,
   "isActive": true,
   "category": "guides"
  }
 ],
 "nextCursor": "eyJwIjoxNDkwLCJzIjoicHJpY2VBc2MiLCJpZCI6IjlBM0U3QzUxLTZEMkYtNEI4QS04RTE1LTdGMEIzQzlEMkE2NCJ9"
}
"""##.utf8)

  /// `ProductDTO`
  static let product = Data(##"""
{
 "title": "Bedouin Coffee Set",
 "kind": "physical",
 "seller": {
  "logoURL": "Siq",
  "storeName": "Wadi Rum Camp & Tours",
  "isVerified": true,
  "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a"
 },
 "currency": "JOD",
 "updatedAt": "2026-11-03T15:45:27Z",
 "reviewCount": 41,
 "id": "2cb24a3a-821d-453c-b8fc-ba016dc1d440",
 "description": "Brass dallah and four finjan cups, with cardamom coffee.",
 "city": "Wadi Rum",
 "isOwned": false,
 "priceMinor": 18000,
 "stock": 20,
 "createdAt": "2026-11-03T14:52:14Z",
 "imageURLs": [
  "petra6"
 ],
 "rating": 4.5,
 "isActive": true,
 "category": "souvenirs"
}
"""##.utf8)

  /// `SellerProfileDTO`
  static let sellerProfile = Data(##"""
{
 "coverURL": "petra5",
 "city": "Wadi Rum",
 "storeName": "Wadi Rum Camp & Tours",
 "reviewCount": 410,
 "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
 "logoURL": "Siq",
 "isVerified": true,
 "productCount": 5,
 "rating": 4.7,
 "userId": "f55a4aba-2377-48ab-be1e-63136d5ceb02",
 "bio": "Zalabia Bedouin guides. Jeep tours, camel treks and nights under the desert stars.",
 "createdAt": "2026-11-03T14:52:14Z"
}
"""##.utf8)

  /// `CartDTO`
  static let cart = Data(##"""
{
 "subtotalMinor": 18000,
 "currency": "JOD",
 "items": [
  {
   "product": {
    "title": "Bedouin Coffee Set",
    "kind": "physical",
    "seller": {
     "isVerified": true,
     "logoURL": "Siq",
     "id": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
     "storeName": "Wadi Rum Camp & Tours"
    },
    "currency": "JOD",
    "updatedAt": "2026-11-03T15:45:27Z",
    "reviewCount": 41,
    "id": "2cb24a3a-821d-453c-b8fc-ba016dc1d440",
    "description": "Brass dallah and four finjan cups, with cardamom coffee.",
    "city": "Wadi Rum",
    "isOwned": false,
    "priceMinor": 18000,
    "stock": 20,
    "createdAt": "2026-11-03T14:52:14Z",
    "imageURLs": [
     "petra6"
    ],
    "rating": 4.5,
    "isActive": true,
    "category": "souvenirs"
   },
   "quantity": 1
  }
 ],
 "itemCount": 1
}
"""##.utf8)

  /// `CheckoutResponseDTO`
  static let checkoutResponse = Data(##"""
{
 "payment": {
  "clientSecret": "mock_55b518d5-1756-40af-b240-f443bf4c14f5",
  "provider": "mock",
  "status": "requiresAction"
 },
 "order": {
  "shippingAddress": {
   "country": "JO",
   "city": "Amman",
   "line1": "Rainbow St",
   "fullName": "C T",
   "phone": "+962790000000"
  },
  "totalMinor": 20500,
  "updatedAt": "2026-11-03T15:56:58Z",
  "shippingMinor": 2500,
  "refundPendingMinor": 0,
  "items": [
   {
    "sellerId": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
    "imageURL": "petra6",
    "unitPriceMinor": 18000,
    "title": "Bedouin Coffee Set",
    "quantity": 1,
    "productId": "2cb24a3a-821d-453c-b8fc-ba016dc1d440"
   }
  ],
  "id": "55b518d5-1756-40af-b240-f443bf4c14f5",
  "currency": "JOD",
  "subtotalMinor": 18000,
  "status": "pendingPayment",
  "createdAt": "2026-11-03T15:56:58Z"
 }
}
"""##.utf8)

  /// `OrderDTO`
  static let order = Data(##"""
{
 "shippingAddress": {
  "country": "JO",
  "city": "Amman",
  "line1": "Rainbow St",
  "fullName": "C T",
  "phone": "+962790000000"
 },
 "totalMinor": 20500,
 "updatedAt": "2026-11-03T15:56:58Z",
 "shippingMinor": 2500,
 "refundPendingMinor": 0,
 "items": [
  {
   "unitPriceMinor": 18000,
   "sellerId": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
   "productId": "2cb24a3a-821d-453c-b8fc-ba016dc1d440",
   "title": "Bedouin Coffee Set",
   "imageURL": "petra6",
   "quantity": 1
  }
 ],
 "id": "55b518d5-1756-40af-b240-f443bf4c14f5",
 "currency": "JOD",
 "subtotalMinor": 18000,
 "status": "paid",
 "createdAt": "2026-11-03T15:56:58Z"
}
"""##.utf8)

  /// `PageDTO<OrderDTO>`
  static let ordersPage = Data(##"""
{
 "items": [
  {
   "shippingAddress": {
    "fullName": "C T",
    "line1": "Rainbow St",
    "city": "Amman",
    "country": "JO",
    "phone": "+962790000000"
   },
   "totalMinor": 20500,
   "updatedAt": "2026-11-03T15:56:58Z",
   "items": [
    {
     "title": "Bedouin Coffee Set",
     "productId": "2cb24a3a-821d-453c-b8fc-ba016dc1d440",
     "quantity": 1,
     "sellerId": "67466ebe-62e7-4589-9a5c-1b66c3b6836a",
     "unitPriceMinor": 18000,
     "imageURL": "petra6"
    }
   ],
   "id": "55b518d5-1756-40af-b240-f443bf4c14f5",
   "shippingMinor": 2500,
   "refundPendingMinor": 0,
   "currency": "JOD",
   "subtotalMinor": 18000,
   "status": "paid",
   "createdAt": "2026-11-03T15:56:58Z"
  }
 ]
}
"""##.utf8)

  /// `[EntitlementDTO]`
  static let entitlements = Data(##"""
[]
"""##.utf8)

  /// `APIErrorBody`
  static let errorBody = Data(##"""
{
 "error": true,
 "reason": "Product not found.",
 "code": "not_found"
}
"""##.utf8)

  /// `SellerStatsDTO`
  static let sellerStats = Data(##"""
{
 "openOrders": 1,
 "currency": "JOD",
 "activeProducts": 4,
 "inactiveProducts": 0,
 "revenueThisMonthMinor": 35000
}
"""##.utf8)

  /// `PageDTO<SellerOrderDTO>`
  static let sellerOrdersPage = Data(##"""
{
 "items": [
  {
   "trackingNumber": "ARX-1",
   "shippingAddress": {
    "fullName": "Demo",
    "line1": "Rainbow St",
    "city": "Amman",
    "country": "JO",
    "phone": "+962790000000"
   },
   "updatedAt": "2026-11-03T14:52:42Z",
   "items": [
    {
     "title": "Nabataean Sun Pendant",
     "productId": "7260a1fe-2e7c-4546-8285-e6d75dbafe87",
     "quantity": 1,
     "sellerId": "db43f9ba-d2de-414a-9006-611fe001458a",
     "unitPriceMinor": 35000,
     "imageURL": "petra6"
    }
   ],
   "id": "7dd02541-372d-49b2-b4de-2f20f88c0827",
   "status": "shipped",
   "refundStatus": "none",
   "currency": "JOD",
   "orderId": "d5ffe107-433d-4c08-aaa1-75437dde0010",
   "buyer": {
    "level": 1,
    "id": "f34a1987-0eb4-4543-bb1c-cfac03f76455",
    "displayName": "Demo Traveler"
   },
   "subtotalMinor": 35000,
   "createdAt": "2026-11-03T14:52:42Z"
  }
 ]
}
"""##.utf8)
}
