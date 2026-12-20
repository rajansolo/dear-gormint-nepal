# Dear Gormint

Frustrated with the bad roads in Kathmandu? This app bills the government for every pothole your bike hits.

It's called `Dear Gormint`. Mount your phone on the bike, hit Start Ride, and it keeps track of the jolts — say, on a ride from Koteshwor to Thamel — and adds up a bill in Nepali Rupees (Rs.).

This is the Nepal edition of the original Bengaluru app. Detection logic is unchanged; only the city, currency (INR → NPR) and rate card were changed.

## Nepal edition features

- **Hotspots map**: jolts from every ride are merged onto one map. Jolts within 25 m of each other count as one spot; a spot hit on 3 or more separate rides is marked *Confirmed*.
- **Pothole warnings**: during a ride the phone says "Pothole ahead, 80 meters" before a spot you have hit on 2+ rides (or any severe spot). It only warns for spots in your direction of travel, above ~11 km/h, with good GPS. Works through helmet earphones; can be turned off on the Hotspots tab.
- **Hello Sarkar complaint**: each ride can produce a ready-made complaint letter in Nepali and English, with a Google Maps link for every pothole spot, as text or PDF. Send it on the [Hello Sarkar portal](https://gunaso.opmcm.gov.np), by WhatsApp/Viber to +977 9851145045, or call 1111.

## Data and privacy

- No account or backend is used.
- Ride summaries are stored as JSON in Application Support.
- Full motion and location telemetry are streamed into per-ride CSV files.
- Sharing occurs only through an explicit iOS share sheet action.
- Deleting a ride deletes its summary and CSV directory.

## Motorcycle warning

Apple warns that prolonged high-amplitude motorcycle vibration may degrade some iPhone camera stabilization and autofocus systems. Use a vibration-dampening mount, understand the hardware risk, and avoid unnecessary prolonged exposure.