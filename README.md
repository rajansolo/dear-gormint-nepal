# Dear Gormint

Frustrated with the bad roads in Kathmandu? This app bills the government for every pothole your bike hits.

It's called `Dear Gormint`. Mount your phone on the bike, hit Start Ride, and it keeps track of the jolts — say, on a ride from Koteshwor to Thamel — and adds up a bill in Nepali Rupees (Rs.).

This is the Nepal edition of the original Bengaluru app. Detection logic is unchanged; only the city, currency (INR → NPR) and rate card were changed.

## Data and privacy

- No account or backend is used.
- Ride summaries are stored as JSON in Application Support.
- Full motion and location telemetry are streamed into per-ride CSV files.
- Sharing occurs only through an explicit iOS share sheet action.
- Deleting a ride deletes its summary and CSV directory.

## Motorcycle warning

Apple warns that prolonged high-amplitude motorcycle vibration may degrade some iPhone camera stabilization and autofocus systems. Use a vibration-dampening mount, understand the hardware risk, and avoid unnecessary prolonged exposure.