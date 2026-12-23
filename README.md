# 1001 Albums Watch

An unofficial, standalone watchOS app for [1001 Albums Generator](https://1001albumsgenerator.com). No iPhone companion app or music account is required.

Enter your project URL or name on the watch. View today's album, choose a rating from 1 to 5 stars, and optionally dictate or write a note. Today's rating is saved on the watch and syncs when you reopen the app online after the album moves to history. You can also rate past albums directly from History. The rated count includes only albums with a star rating.

Use the gear button to test and change your project URL. The last project response is available offline; direct history ratings require a connection. Rating uses the site's undocumented web endpoint and may stop working if it changes.

## Development

Open `AlbumsWatch.xcodeproj` in Xcode and run the `AlbumsWatch` scheme on a watchOS simulator. The app supports watchOS 10 or later. To install on a physical watch, select your development team in Signing & Capabilities.

Run core tests with `xcrun swift test`. The decoding fixture is a trimmed, sanitized sample based on the public `test` project response. Tests do not submit ratings to the service. To regenerate the Xcode project after adding app files, run `ruby Tools/generate_project.rb` with the `xcodeproj` gem installed.
