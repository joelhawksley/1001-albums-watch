# NanoAlbums

An unofficial, standalone watchOS app for [1001 Albums Generator](https://1001albumsgenerator.com). No iPhone companion app or music account is required.

Enter your project name or paste your project page address, such as `https://1001albumsgenerator.com/your-project`. Share links aren't project addresses, so the app asks for the project page instead. Rate the previous album from 1 to 5 stars, optionally dictate or write a note, and send it straight to the site. If the previous album already has a star rating, the app shows that it has been rated instead of offering another rating. The rated count includes only albums with a star rating.

Use the gear button to test and change your project path. The last project response is available offline, but submitting a rating requires a connection. Rating uses the site's undocumented web endpoint and may stop working if it changes.

## Development

Open `WatchAlbums.xcodeproj` in Xcode and run the `WatchAlbums` scheme on a watchOS simulator. The app supports watchOS 10 or later. To install on a physical watch, select your development team in Signing & Capabilities.

Run core tests with `xcrun swift test`. The decoding fixture is a trimmed, sanitized sample based on the public `test` project response. Tests do not submit ratings to the service. To regenerate the Xcode project after adding app files, run `ruby Tools/generate_project.rb` with the `xcodeproj` gem installed.

Install [gh-signoff](https://github.com/basecamp/gh-signoff) with `gh extension install basecamp/gh-signoff`. Push your commit, then run `bin/ci` on your Mac to run the core tests and sign off on GitHub if they pass.
