# Place photo credits

Photos of the three places, from Wikimedia Commons. Each folder mirrors the public Supabase Storage
bucket `place-images` (object path = `<slug>/<file>.jpg`, the value stored in `places.images`; the
first one is the card / hero image).

Changes made to every file: resized to 1600 px on the long edge, converted to sRGB JPEG (quality
76–82), metadata stripped. The four bundled copies in `Dalil/Resources/Images.xcassets`
(`qusayr-amra-exterior`, `qusayr-amra-dome-zodiac`, `qasr-kharana-exterior`, `qasr-kharana-courtyard`)
are the same photos resized to 1200 px.

All licences require attribution (author + licence + link). CC BY-SA also requires that adapted
versions are shared under the same licence; these resized copies are therefore CC BY-SA too.

| File (bucket path) | Shows | Commons title | Author | Licence | Source |
|---|---|---|---|---|---|
| `petra/petra-monastery.jpg` | Ad-Deir (the Monastery), front | The Monastery, Petra, Jordan4.jpg | Diego Delso | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0) | https://commons.wikimedia.org/wiki/File:The_Monastery,_Petra,_Jordan4.jpg |
| `petra/petra-royal-tombs.jpg` | Royal Tombs with camels in front | Camels in front of the tombs, Petra, Jordan.jpg | Diego Delso | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0) | https://commons.wikimedia.org/wiki/File:Camels_in_front_of_the_tombs,_Petra,_Jordan.jpg |
| `petra/petra-siq.jpg` | The Siq gorge | Al-Siq, Petra, Jordan3.jpg | Diego Delso | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0) | https://commons.wikimedia.org/wiki/File:Al-Siq,_Petra,_Jordan3.jpg |
| `qusayr-amra/qusayr-amra-exterior.jpg` | Bath house, domes and vaults | Qusayr Amra.jpg | Daniel Case | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | https://commons.wikimedia.org/wiki/File:Qusayr_Amra.jpg |
| `qusayr-amra/qusayr-amra-dome-zodiac.jpg` | Dome of the caldarium with the zodiac fresco | Qusayr Amra dome with zodiac DSCF4893.jpg | R Prazeres | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | https://commons.wikimedia.org/wiki/File:Qusayr_Amra_dome_with_zodiac_DSCF4893.jpg |
| `qusayr-amra/qusayr-amra-desert-view.jpg` | The castle in the desert steppe | Qasr Amra-02-2010-gje.jpg | Gerd Eichmann | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | https://commons.wikimedia.org/wiki/File:Qasr_Amra-02-2010-gje.jpg |
| `qasr-kharana/qasr-kharana-exterior.jpg` | The fortress, corner view across the desert | Qasr Kharana in Jordan.jpg | High Contrast | [CC BY 3.0 DE](https://creativecommons.org/licenses/by/3.0/de/deed.en) | https://commons.wikimedia.org/wiki/File:Qasr_Kharana_in_Jordan.jpg |
| `qasr-kharana/qasr-kharana-courtyard.jpg` | Inner courtyard, two storeys of rooms | Qasr Kharana courtyard.jpg | Daniel Case | [CC BY-SA 3.0](https://creativecommons.org/licenses/by-sa/3.0/) | https://commons.wikimedia.org/wiki/File:Qasr_Kharana_courtyard.jpg |
| `qasr-kharana/qasr-kharana-facade.jpg` | Entrance facade | Qasr Kharana-06-2010-gje.jpg | Gerd Eichmann | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | https://commons.wikimedia.org/wiki/File:Qasr_Kharana-06-2010-gje.jpg |

## In-app attribution still needed

The app has no credits / licences screen yet. Before release add one (for example Settings → About →
Photo credits) listing, per photo: "<title> by <author>, <licence> (link), via Wikimedia Commons,
resized". A short line such as "Photo: Diego Delso, CC BY-SA 3.0" under the gallery also satisfies
the licences when it links to the source.

## Other bundled photos (not from Commons)

`petra-treasury-camels`, `petra-monastery-above` and `petra-monastery-cave-frame` predate this folder
and have no recorded source or licence. Check where they came from before release, or swap them for
the photos above.
