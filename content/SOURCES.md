# Content sources

Where every fact in `content/places/*`, the place rows in `supabase/seeds/01_core.sql`,
`supabase/content/20261202_focus_three_places.sql` and `20261228_six_new_places.sql`, and `SampleData`
comes from. Last checked **2026-12-02** (Petra and the two castles) and **2026-12-28** (the six others). When a fact changes, update all four places and the narration scripts.

Layout per place (`content/places/<slug>/`):

| File | Used for |
| --- | --- |
| `en.md`, `ar.md` | Source text for `places.description` / `description_ar`, `key_facts` / `key_facts_ar` and the visiting info (front matter holds hours, fees, coordinates). |
| `narration.en.txt`, `narration.ar.txt` | Spoken script for the "Listen" button (about 1 minute each). No prices or hours, because those change. Numbers are written out so text-to-speech reads them correctly. Generate MP3s with the ElevenLabs connector or `tools/narration/generate_narration.py`, then upload to `place-audio/<slug>/narration.<en\|ar>.mp3`. |

## Petra

| Fact | Value | Source |
| --- | --- | --- |
| Opening hours | 06:00–18:00 from 2 March to 1 October; 06:30–17:00 from 2 October to 1 March | visitpetra.jo (Petra Development & Tourism Region Authority) |
| Hours in the database | Winter schedule (06:30–17:00). `opening_hours` holds one weekly schedule, so **switch it to 06:00–18:00 on 2 March** (and back on 2 October). | — |
| Tickets, foreign visitors staying ≥ 1 night | 50 / 55 / 60 JD for 1 / 2 / 3 days | visitpetra.jo, visitjordan.com |
| Tickets, same-day visitors | 90 JD | visitpetra.jo, visitjordan.com |
| Children under 12 | Free | visitpetra.jo |
| Jordan Pass | 70 / 75 / 80 JD (1 / 2 / 3 Petra days), includes Petra and both castles | jordanpass.jo |
| Coordinates | 30.3286, 35.4419 | Wikipedia, "Petra" |
| Roman annexation | 106 CE | Wikipedia, "Petra" / "Nabataean Kingdom" |
| UNESCO listing | 1985 | UNESCO World Heritage List no. 326 (site pages returned 403; criteria text taken from search results quoting it) |
| New 7 Wonders | 2007 | Wikipedia, "New 7 Wonders of the World" |
| Siq length | About 1.2 km | visitpetra.jo, Wikipedia |
| Al-Khazneh facade | About 37 m high, 24 m wide | Wikipedia, "Al-Khazneh" |

## Qusayr Amra

| Fact | Value | Source |
| --- | --- | --- |
| Opening hours | 08:00–17:00 daily | jordanpass.jo site listing |
| Ticket, foreign visitors | 3 JD; included in the Jordan Pass | visitjordan.com official fee table (Wikipedia's 1 JD is out of date) |
| Coordinates | 31.8017, 36.5873 | Wikipedia, "Qusayr 'Amra" |
| Built | About 723–743 CE, most likely by al-Walid ibn Yazid (later al-Walid II) | Wikipedia, "Qusayr 'Amra" |
| UNESCO listing | 1985 | UNESCO World Heritage List no. 327 (see note above) |
| Dome of the caldarium | About 35 constellations; one of the earliest surviving pictures of the night sky on a dome | Wikipedia, "Qusayr 'Amra" |
| Distance | 21 km south-west of Al-Azraq; about 85 km east of Amman | Wikipedia |

## Qasr Kharana

| Fact | Value | Source |
| --- | --- | --- |
| Opening hours | 08:00–17:00 daily | jordanpass.jo site listing |
| Ticket, foreign visitors | 3 JD; included in the Jordan Pass | visitjordan.com official fee table |
| Coordinates | 31.7289, 36.4628 | Wikipedia, "Qasr Kharana" |
| Inscription | 24 November 710 CE (92 AH), in an upper room | Wikipedia, "Qasr Kharana" |
| Size | About 35 m square, two storeys, about 60 rooms around a courtyard | Wikipedia, "Qasr Kharana" |
| Purpose | Probably a meeting place between the Umayyads and Bedouin leaders; the slits are too narrow for defence | Wikipedia, "Qasr Kharana" |

## Jordan Museum

| Fact | Value | Source |
| --- | --- | --- |
| Opening hours | Saturday–Thursday 09:00–17:00, Friday 15:00–18:00, closed on Tuesday | [museums.visitjordan.com](https://museums.visitjordan.com/en/Museum/5) |
| Ticket | 5 JD foreign visitors, 1 JD Jordanians and residents | visitjordan.com blog |
| Accessible, 1.5 million years of history | Yes | museums.visitjordan.com |
| Opened | 2014 | Wikipedia, "The Jordan Museum" |
| 'Ain Ghazal statues | About 9,000 years old, plaster over reeds, some with two heads | Wikipedia, "'Ain Ghazal statues" |
| Copper Scroll | Found near the Dead Sea, a list of hidden treasure | Wikipedia, "Copper Scroll" |
| Coordinates | — | OpenStreetMap |

## Wadi Rum

| Fact | Value | Source |
| --- | --- | --- |
| UNESCO listing | 2011; about 25,000 carvings and 20,000 inscriptions, 12,000 years of people | UNESCO World Heritage List no. 1377 |
| Size and place | About 720 km², about 60 km east of Aqaba | Wikipedia, "Wadi Rum" |
| Highest mountain | Jabal Umm ad Dami, above 1,840 m | Wikipedia |
| Um Frouth bridge | About 15 m above the sand | Tour operators, travel guides |
| Entry | 5 JD, included in the Jordan Pass | visitjordan.com, jordanpass.jo |
| Visitor centre hours | About 08:00–16:00 in winter, until 18:00 in summer (winter hours in the database) | One third-party page only, so the text says "about" |

## King Abdullah I Mosque

| Fact | Value | Source |
| --- | --- | --- |
| Built | 1982–1989, in memory of King Abdullah I | Wikipedia, "King Abdullah I Mosque" |
| Dome | About 35 m across, no pillar inside | Wikipedia |
| Visitor hours | Saturday–Thursday 08:00–16:00, not at prayer times; Friday for worshippers | AAA travel guide |
| Ticket | 2 JD for tourists, robes for women free | Holidify, travel guides |

## Royal Automobile Museum

| Fact | Value | Source |
| --- | --- | --- |
| Opening hours | 10:00–19:00, Friday 11:00–19:00, closed on Tuesday | [museums.visitjordan.com](https://museums.visitjordan.com/en/Museum/22) |
| Ticket | About 5 JD foreign visitors, 3 JD residents; not in the Jordan Pass | Travel guides |
| Opened | 2003, by King Abdullah II in memory of King Hussein | Wikipedia, "Royal Automobile Museum" |
| Collection | About 80 vehicles, the oldest from 1916; the rover of the film The Martian | museums.visitjordan.com, Wikipedia |

## Hashem Restaurant

| Fact | Value | Source |
| --- | --- | --- |
| Opening hours | 24 hours, every day | OpenStreetMap, World's 50 Best Discovery |
| Food | Falafel, hummus, ful, no meat | World's 50 Best Discovery, Wikivoyage |
| Price | About 3 JD per person (2018), so the text gives no exact price | Wikivoyage, "Amman" |
| Coordinates | — | OpenStreetMap |

## Souk Jara

| Fact | Value | Source |
| --- | --- | --- |
| Season and hours | Fridays about 10:00–22:00, mid-May to mid-September | visitjordan.com, travel guides |
| Season in the database | `opening_hours.season` = `{"from": "05-15", "to": "09-15"}`. **Check the real dates every spring.** | — |
| Started | 2005, by the Jabal Amman residents' association (JARA) | Travel guides |
| Entry | Free | Travel guides |

## Unverified or conflicting (kept out of the app text)

- **Castle seasonal hours:** Wikipedia gives 08:00–18:00 in summer and 08:00–16:00 in winter for
  Kharana; the official listing says 08:00–17:00. The app uses 08:00–17:00 and says winter hours
  are often shorter.
- **Petra by Night:** the official 2025 listing says Sunday–Thursday, 30 JD; other sources say
  Monday, Wednesday and Thursday. The app only says it runs on some evenings.
- **Siq wall height:** about 80 m per the Petra authority; other sources say 91–200 m. Not used.
- **Petra Museum opening year** and **Monastery step count:** not confirmed. Not used.
- **Kharana distance from Amman:** 60 km vs 65 km. The app says "about 60 km".
- **Six Kings panel:** two of the six identifications are disputed. The app does not name them.
- **Wadi Rum entry fee:** one 2025 guide says 7 JD; the official pages say 5 JD. The app uses 5 JD.
- **King Abdullah I Mosque capacity:** 3,000 to 10,000 depending on the source. The app says "thousands".
- **Hashem's founding year:** 1952 or 1956 depending on the source. The app says "since the 1950s".
- **The car in the Royal Automobile Museum's AR model:** its make is not confirmed. The app does not name it.
