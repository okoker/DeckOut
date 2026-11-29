import Foundation
import Testing

// The weather script runs against a fake curl (Fixtures/weather/bin); nothing here goes online.

private let bbcLink = " href=https://www.bbc.co.uk/weather/2643743"

/// Runs the shipped weather script with `settings` as its argument. `curl` is the text the fake curl logged
/// (every argument on its own line), empty when curl never ran.
func runWeather(_ settings: String, geocode: String = "geocode-london.json", env: [String: String] = [:]) throws
    -> (status: Int32, out: String, curl: String) {
    let fixtures = repoRoot.appendingPathComponent("Tests/DeckCoreTests/Fixtures/weather")
    let log = FileManager.default.temporaryDirectory.appendingPathComponent("weather-curl-\(UUID().uuidString).log")
    defer { try? FileManager.default.removeItem(at: log) }
    let process = Process()
    process.executableURL = repoRoot.appendingPathComponent("Packaging/Resources/blocks/weather.10m.sh")
    process.arguments = [settings]
    var environment = [
        "PATH": "\(fixtures.appendingPathComponent("bin").path):/usr/bin:/bin",
        "FIXTURES": fixtures.path, "GEOCODE_FIXTURE": fixtures.appendingPathComponent(geocode).path,
        "CURL_LOG": log.path,
    ]
    environment.merge(env) { _, new in new }
    process.environment = environment
    let stdout = Pipe()
    process.standardOutput = stdout
    process.standardError = FileHandle.nullDevice
    try process.run()
    let out = stdout.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    return (process.terminationStatus, String(decoding: out, as: UTF8.self),
            (try? String(contentsOf: log, encoding: .utf8)) ?? "")
}

@Test func weatherForTheNextThreeDays() throws {                    // T-237
    let days = "11° | top=\u{1F326}\u{FE0F} label=SUN\(bbcLink)\n13° | top=\u{26C5} label=MON\n0° | top=\u{1F327}\u{FE0F} label=TUE\n"
    let run = try runWeather("London,days,celsius")
    #expect(run.status == 0 && run.out == days)
    #expect(try runWeather("London", env: ["LANG": "tr_TR.UTF-8", "LC_ALL": "de_DE.UTF-8"]).out == days)   // any Mac language
}

@Test func weatherForTheNextHoursAtNight() throws {                 // T-238
    #expect(try runWeather("London,hours").out ==
            "11° | top=\u{1F319} label=NOW\(bbcLink)\n11° | top=\u{2601}\u{FE0F} label=18:00\n10° | top=\u{26C8}\u{FE0F} label=19:00\n")
}

@Test func weatherSettingsWords() throws {                          // T-239
    let paris = try runWeather("Paris, US,Hours,FAHRENHEIT")
    #expect(paris.curl.contains("name=Paris, US") && paris.curl.contains("forecast_hours=3") && paris.curl.contains("temperature_unit=fahrenheit"))
    let london = try runWeather("London")
    #expect(london.curl.contains("forecast_days=3") && !london.curl.contains("temperature_unit"))
    #expect(try runWeather("São Paulo,days").curl.contains("name=São Paulo"))
}

@Test func weatherFailsWithoutAPlace() throws {                     // T-240
    for settings in ["", "days,celsius"] {
        let run = try runWeather(settings)
        #expect(run.status != 0 && run.out.isEmpty && run.curl.isEmpty)
    }
    let nowhere = try runWeather("Atlantis", geocode: "geocode-none.json")
    #expect(nowhere.status != 0 && nowhere.out.isEmpty)
    let down = try runWeather("London", env: ["CURL_FAIL": "1"])
    #expect(down.status != 0 && down.out.isEmpty)
}

@Test func weatherFailsOnAnAnswerWithMissingOrOddValues() throws {  // T-241
    // A value that is missing or isn't a number or an id must end the run with nothing printed, never a
    // made-up figure or text carried into the block or the link.
    let runs = [
        try runWeather("London", env: ["DAYS_FIXTURE": "days-no-temperature.json"]),
        try runWeather("London", env: ["DAYS_FIXTURE": "days-odd-temperature.json"]),
        try runWeather("London", geocode: "geocode-no-id.json"),
        try runWeather("London", geocode: "geocode-odd-id.json"),
    ]
    for run in runs { #expect(run.status != 0 && run.out.isEmpty) }
}
