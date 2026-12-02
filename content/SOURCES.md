# Content sources

Where every fact in `content/places/*`, the place rows in `supabase/seeds/01_core.sql` and
`supabase/content/20261202_focus_three_places.sql`, and `SampleData` comes from. Last checked
**2026-12-02**. When a fact changes, update all four places and the narration scripts.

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
