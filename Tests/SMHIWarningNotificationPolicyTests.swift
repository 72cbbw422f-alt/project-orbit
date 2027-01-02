import XCTest
import CoreLocation

final class SMHIWarningNotificationPolicyTests: XCTestCase {

    func testSMHIPayloadParserReadsOfficialTestTwoShapeAndIgnoresMessageAreas() throws {
        // Trimmed fixture based on SMHI's published test_2.json example.
        let payload = #"""
        [{
          "id": 1,
          "event": {"sv": "Vind", "en": "Wind", "code": "WIND"},
          "warningAreas": [
            {
              "id": 1,
              "approximateStart": "2021-09-16T08:00:00.000Z",
              "approximateEnd": "2021-09-20T08:00:00.000Z",
              "areaName": {"sv": "TEST Västra Götalands län"},
              "warningLevel": {"sv": "Gul", "code": "YELLOW"},
              "eventDescription": {"sv": "Vind"},
              "affectedAreas": [{"id": 14, "sv": "Västra Götalands län"}],
              "descriptions": [
                {"title": {"code": "WHERE"}, "text": {"sv": "TEST Västra Götalands län"}},
                {"title": {"code": "INCIDENT"}, "text": {"sv": "Testbeskrivning"}},
                {"title": {"code": "AFFECT"}, "text": {"sv": "Testpåverkan"}}
              ],
              "area": {
                "type": "Feature",
                "geometry": {
                  "type": "Polygon",
                  "coordinates": [[[12.44751,57.762799],[13.161621,57.809651],[12.744141,58.019737],[12.44751,57.762799]]]
                }
              }
            },
            {
              "id": 2,
              "approximateStart": "2021-09-16T08:00:00.000Z",
              "approximateEnd": "2021-09-20T08:00:00.000Z",
              "areaName": {"sv": "TEST Stockholms län"},
              "warningLevel": {"sv": "Meddelande", "code": "MESSAGE"},
              "area": {
                "type": "Feature",
                "geometry": {"type": "Polygon", "coordinates": [[[17,59],[18,59],[18,60],[17,59]]]}
              }
            }
          ]
        }]
        """#.data(using: .utf8)!

        let now = SMHIWarningNotificationPolicy.parseDate("2021-09-17T08:00:00Z")!
        let warnings = try SMHIWarningPayloadParser.parse(payload, now: now)

        XCTAssertEqual(warnings.count, 1)
        XCTAssertEqual(warnings.first?.id, "1-1")
        XCTAssertEqual(warnings.first?.level, "Gul")
        XCTAssertEqual(warnings.first?.area, "TEST Västra Götalands län")
        XCTAssertEqual(warnings.first?.description, "Testbeskrivning")
        XCTAssertEqual(warnings.first?.advice, "Testpåverkan")
        XCTAssertEqual(warnings.first?.geometryType, "Polygon")
    }

    func testSMHIPayloadParserRejectsMalformedAndInvertedValidityIntervals() throws {
        let payload = #"""
        [{
          "id": "invalid",
          "event": {"sv": "Vind"},
          "warningAreas": [
            {
              "id": 1,
              "approximateStart": "bad",
              "warningLevel": {"sv": "Gul", "code": "YELLOW"},
              "area": {"geometry": {"type": "Polygon", "coordinates": []}}
            },
            {
              "id": 2,
              "approximateStart": "2027-01-01T12:00:00Z",
              "approximateEnd": "2027-01-01T11:00:00Z",
              "warningLevel": {"sv": "Gul", "code": "YELLOW"},
              "area": {"geometry": {"type": "Polygon", "coordinates": []}}
            }
          ]
        }]
        """#.data(using: .utf8)!

        let now = SMHIWarningNotificationPolicy.parseDate("2027-01-01T10:00:00Z")!
        XCTAssertTrue(try SMHIWarningPayloadParser.parse(payload, now: now).isEmpty)
    }

    func testSMHIPayloadParserRejectsNonArrayRoot() {
        let payload = Data(#"{"id":1}"#.utf8)
        XCTAssertThrowsError(try SMHIWarningPayloadParser.parse(payload))
    }


    func testSMHIInboxFingerprintUsesWarningIdentityAndStartNotMutableCopy() {
        let first = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "warning-42-area-7", start: "2026-11-22T08:00:00Z"
        )
        let changedSeveritySameWarning = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "warning-42-area-7", start: "2026-11-22T08:00:00Z"
        )
        let separateArea = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "warning-42-area-8", start: "2026-11-22T08:00:00Z"
        )
        let separateEpisode = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "warning-42-area-7", start: "2026-11-22T10:00:00Z"
        )

        XCTAssertEqual(first, changedSeveritySameWarning)
        XCTAssertNotEqual(first, separateArea)
        XCTAssertNotEqual(first, separateEpisode)
    }

    func testSeverityOrWordingChangeDoesNotCreateNewWarningEpisode() {
        // The mutable presentation fields are deliberately excluded from the
        // event fingerprint, so a severity/title update remains the same episode.
        let beforeUpdate = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "warning-42-area-7", start: "2026-11-22T08:00:00Z"
        )!
        let afterUpdate = SMHIWarningNotificationPolicy.smhiEventFingerprint(
            warningID: "warning-42-area-7", start: "2026-11-22T08:00:00Z"
        )!
        let transition = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: [afterUpdate], previous: [beforeUpdate], hasBaseline: true
        )

        XCTAssertTrue(transition.newlyActive.isEmpty)
        XCTAssertEqual(transition.retainedBaseline, [beforeUpdate])
    }

    func testNationalBaselineMigrationDoesNotMarkExistingWarningsAsNew() {
        let legacy = Set(["warning-1|Gul|Kraftigt regn", "warning-2|Orange|Hård vind"])
        let current = Set(["smhi|warning-1|2026-11-22T08:00:00Z", "smhi|warning-2|2026-11-22T09:00:00Z"])
        let legacyCurrent = Set(["warning-1|Gul|Kraftigt regn", "warning-2|Orange|Hård vind"])

        XCTAssertFalse(SMHIWarningNotificationPolicy.hasNewNationalWarnings(
            current: current, previous: legacy, legacyCurrent: legacyCurrent, hasBaseline: true
        ))
    }

    func testNationalBaselineMigrationStillDetectsActuallyNewWarning() {
        let legacy = Set(["warning-1|Gul|Kraftigt regn"])
        let current = Set(["smhi|warning-1|2026-11-22T08:00:00Z", "smhi|warning-2|2026-11-22T09:00:00Z"])
        let legacyCurrent = Set(["warning-1|Gul|Kraftigt regn", "warning-2|Orange|Hård vind"])

        XCTAssertTrue(SMHIWarningNotificationPolicy.hasNewNationalWarnings(
            current: current, previous: legacy, legacyCurrent: legacyCurrent, hasBaseline: true
        ))
    }

    func testFirstNationalBaselineDoesNotMarkExistingWarningsAsNew() {
        XCTAssertFalse(SMHIWarningNotificationPolicy.hasNewNationalWarnings(
            current: ["smhi|warning-1|2026-11-22T08:00:00Z"], previous: [],
            legacyCurrent: ["warning-1|Gul|Kraftigt regn"], hasBaseline: false
        ))
    }

    func testStableNationalBaselineDetectsNewEpisode() {
        XCTAssertTrue(SMHIWarningNotificationPolicy.hasNewNationalWarnings(
            current: ["smhi|warning-1|2026-11-22T08:00:00Z", "smhi|warning-2|2026-11-22T09:00:00Z"],
            previous: ["smhi|warning-1|2026-11-22T08:00:00Z"],
            legacyCurrent: [], hasBaseline: true
        ))
    }

    func testSMHIInboxFingerprintRejectsMissingIdentity() {
        XCTAssertNil(SMHIWarningNotificationPolicy.smhiEventFingerprint(warningID: nil, start: "2026-11-22T08:00:00Z"))
        XCTAssertNil(SMHIWarningNotificationPolicy.smhiEventFingerprint(warningID: "warning-42", start: nil))
    }

    func testInboxLoadGenerationRejectsOlderRefresh() {
        let older = UUID()
        let newer = UUID()
        XCTAssertFalse(SMHIWarningNotificationPolicy.isCurrentInboxLoad(older, currentGeneration: newer))
        XCTAssertTrue(SMHIWarningNotificationPolicy.isCurrentInboxLoad(newer, currentGeneration: newer))
    }

    func testEndedWarningReleasesItsInMemoryNotificationClaim() {
        let scheduled: Set<String> = ["still-active", "ended"]
        let current: Set<String> = ["still-active"]

        let retained = SMHIWarningNotificationPolicy.retainedScheduledSignatures(
            scheduled: scheduled,
            current: current
        )

        XCTAssertEqual(retained, ["still-active"])
        XCTAssertFalse(retained.contains("ended"))

        // If the same warning later reappears, it is no longer blocked by
        // an in-memory claim from its previous active episode.
        let reappeared = SMHIWarningNotificationPolicy.retainedScheduledSignatures(
            scheduled: retained,
            current: ["still-active", "ended"]
        )
        XCTAssertFalse(reappeared.contains("ended"))
    }

    func testFirstObservationEstablishesBaselineWithoutNotifyingExistingWarnings() {
        XCTAssertTrue(SMHIWarningNotificationPolicy.newlyActiveSignatures(current: ["a", "b"], previous: [], hasBaseline: false).isEmpty)
    }

    func testOnlyNewOrChangedActiveSignaturesAreSelected() {
        XCTAssertEqual(SMHIWarningNotificationPolicy.newlyActiveSignatures(current: ["a", "b-new"], previous: ["a", "b"], hasBaseline: true), ["b-new"])
    }

    func testPreviouslyEndedWarningCanNotifyIfItBecomesActiveAgain() {
        XCTAssertEqual(SMHIWarningNotificationPolicy.newlyActiveSignatures(current: ["a"], previous: [], hasBaseline: true), ["a"])
    }

    func testNoNewWarningsProducesEmptySelection() {
        XCTAssertTrue(SMHIWarningNotificationPolicy.newlyActiveSignatures(current: ["a"], previous: ["a"], hasBaseline: true).isEmpty)
    }

    func testActiveWarningTransitionDropsEndedWarningsFromBaseline() {
        let transition = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: ["still-active"],
            previous: ["still-active", "ended"],
            hasBaseline: true
        )
        XCTAssertTrue(transition.newlyActive.isEmpty)
        XCTAssertEqual(transition.retainedBaseline, ["still-active"])
    }

    func testReappearingWarningIsNewAfterItWasRemovedFromBaseline() {
        let ended = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: [],
            previous: ["warning-a"],
            hasBaseline: true
        )
        XCTAssertTrue(ended.retainedBaseline.isEmpty)

        let reappeared = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: ["warning-a"],
            previous: ended.retainedBaseline,
            hasBaseline: true
        )
        XCTAssertEqual(reappeared.newlyActive, ["warning-a"])
        XCTAssertTrue(reappeared.retainedBaseline.isEmpty)
    }

    func testUnscheduledNewWarningRemainsEligibleUntilAccepted() {
        let firstCheck = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: ["already-known", "new-warning"],
            previous: ["already-known"],
            hasBaseline: true
        )
        XCTAssertEqual(firstCheck.newlyActive, ["new-warning"])
        XCTAssertEqual(firstCheck.retainedBaseline, ["already-known"])

        // Simulate iOS accepting the request: runtime then records the signature.
        let afterAccepted = firstCheck.retainedBaseline.union(firstCheck.newlyActive)
        let nextCheck = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: ["already-known", "new-warning"],
            previous: afterAccepted,
            hasBaseline: true
        )
        XCTAssertTrue(nextCheck.newlyActive.isEmpty)
    }

    func testFirstActiveWarningObservationCreatesBaselineWithoutNotification() {
        let transition = SMHIWarningNotificationPolicy.activeWarningTransition(
            current: ["warning-a", "warning-b"],
            previous: [],
            hasBaseline: false
        )
        XCTAssertTrue(transition.newlyActive.isEmpty)
        XCTAssertEqual(transition.retainedBaseline, ["warning-a", "warning-b"])
    }

    func testParsesISO8601WithFractionalSeconds() {
        XCTAssertNotNil(SMHIWarningNotificationPolicy.parseDate("2026-11-21T10:15:30.123Z"))
    }

    func testParsesISO8601WithoutFractionalSeconds() {
        XCTAssertNotNil(SMHIWarningNotificationPolicy.parseDate("2026-11-21T10:15:30Z"))
    }

    func testParsesTimezoneLessTimestampAsSwedishLocalTime() {
        let value = "2026-01-15T12:30:00"
        let parsed = SMHIWarningNotificationPolicy.parseDate(value)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "sv_SE")
        formatter.timeZone = TimeZone(identifier: "Europe/Stockholm")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        XCTAssertEqual(parsed, formatter.date(from: value))
    }

    func testRejectsMalformedTimestamp() {
        XCTAssertNil(SMHIWarningNotificationPolicy.parseDate("not-a-date"))
    }

    func testSMHICheckGenerationRejectsSupersededResponses() {
        XCTAssertFalse(SMHIWarningNotificationPolicy.isCurrentCheck("older", storedGeneration: "newer"))
        XCTAssertTrue(SMHIWarningNotificationPolicy.isCurrentCheck("current", storedGeneration: "current"))
        XCTAssertFalse(SMHIWarningNotificationPolicy.isCurrentCheck("current", storedGeneration: nil))
    }

    func testSMHIWarningDisplayLevelUsesCanonicalSeverityAsFallback() {
        let red = SMHIWarning(
            id: "red-1", title: "Vind", level: "Meddelande", severityRank: 3,
            area: "Testområde", start: "2027-01-02T10:00:00Z", end: "2027-01-02T12:00:00Z",
            description: "", advice: ""
        )
        let orange = SMHIWarning(
            id: "orange-1", title: "Vind", level: "Meddelande", severityRank: 2,
            area: "Testområde", start: "2027-01-02T10:00:00Z", end: "2027-01-02T12:00:00Z",
            description: "", advice: ""
        )
        let yellow = SMHIWarning(
            id: "yellow-1", title: "Vind", level: "Meddelande", severityRank: 1,
            area: "Testområde", start: "2027-01-02T10:00:00Z", end: "2027-01-02T12:00:00Z",
            description: "", advice: ""
        )
        let localized = SMHIWarning(
            id: "localized-1", title: "Vind", level: "Gul", severityRank: 1,
            area: "Testområde", start: "2027-01-02T10:00:00Z", end: "2027-01-02T12:00:00Z",
            description: "", advice: ""
        )

        XCTAssertEqual(red.displayLevel, "Röd")
        XCTAssertEqual(orange.displayLevel, "Orange")
        XCTAssertEqual(yellow.displayLevel, "Gul")
        XCTAssertEqual(localized.displayLevel, "Gul")
    }

    func testUpcomingWarningPolicyAcceptsCanonicalSeverityWithoutLocalizedLabel() {
        let now = SMHIWarningNotificationPolicy.parseDate("2027-01-02T08:00:00Z")!
        let fireDate = SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Meddelande",
            severityRank: 3,
            start: "2027-01-02T10:00:00Z",
            end: "2027-01-02T12:00:00Z",
            now: now
        )
        XCTAssertEqual(fireDate, SMHIWarningNotificationPolicy.parseDate("2027-01-02T10:00:00Z"))
    }

    func testForegroundPolicyAcceptsFreshActiveSwedishLocalWarning() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Gul", scheduledAt: now.timeIntervalSince1970 - 30,
            start: "2026-01-01T10:00:00", end: "", now: now
        ))
    }

    func testForegroundPolicyAcceptsCanonicalSeverityWithoutLocalizedLabel() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertTrue(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Meddelande", severityRank: 3,
            scheduledAt: now.timeIntervalSince1970 - 30,
            start: "2026-01-01T10:00:00", end: "", now: now
        ))
    }

    func testForegroundPolicyRejectsUnknownLevel() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Meddelande", scheduledAt: now.timeIntervalSince1970,
            start: "2026-01-01T10:00:00", end: "", now: now
        ))
    }

    func testForegroundPolicyRejectsStaleFutureAndExpiredRequests() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let fresh = now.timeIntervalSince1970 - 30
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(level: "Orange", scheduledAt: fresh - 700, start: "2026-01-01T10:00:00", end: "", now: now))
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(level: "Röd", scheduledAt: fresh, start: "2027-02-01T10:00:00", end: "", now: now))
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(level: "Gul", scheduledAt: fresh, start: "2026-01-01T10:00:00", end: "2026-01-01T11:00:00", now: now))
    }

    func testScheduledStartForegroundPolicyAllowsOldScheduleTimestampAtValidStart() {
        let scheduledAt = Date(timeIntervalSince1970: 1_800_000_000)
        let now = scheduledAt.addingTimeInterval(3 * 60 * 60)
        XCTAssertTrue(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Gul",
            scheduledAt: scheduledAt.timeIntervalSince1970,
            start: "2027-01-15T11:00:00Z",
            end: "2027-01-15T14:00:00Z",
            now: now,
            isScheduledStart: true
        ))
    }

    func testScheduledStartForegroundPolicyStillRejectsExpiredWarning() {
        let scheduledAt = Date(timeIntervalSince1970: 1_800_000_000)
        let now = scheduledAt.addingTimeInterval(5 * 60 * 60)
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(
            level: "Orange",
            scheduledAt: scheduledAt.timeIntervalSince1970,
            start: "2027-01-15T09:00:00Z",
            end: "2027-01-15T12:00:00Z",
            now: now,
            isScheduledStart: true
        ))
    }

    func testForegroundPolicyRejectsMalformedStartAndEnd() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(level: "Gul", scheduledAt: now.timeIntervalSince1970, start: "bad", end: "", now: now))
        XCTAssertFalse(SMHIWarningNotificationPolicy.shouldPresentInForeground(level: "Gul", scheduledAt: now.timeIntervalSince1970, start: "2026-01-01T10:00:00", end: "bad", now: now))
    }
    func testUpcomingWarningPolicyReturnsExactFutureStart() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let expected = now.addingTimeInterval(5 * 60 * 60)
        let fireDate = SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Gul",
            start: "2027-01-15T13:00:00Z",
            end: "2027-01-15T16:00:00Z",
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        XCTAssertEqual(fireDate, expected)
        XCTAssertGreaterThan(fireDate ?? .distantPast, now)
    }

    func testUpcomingWarningPolicyRejectsActiveExpiredAndDistantWarnings() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Orange", start: "2027-01-15T07:00:00Z", end: "", now: now
        ))
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Gul", start: "2026-12-01T10:00:00Z", end: "", now: now
        ))
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Röd", start: "2027-01-20T10:00:00Z", end: "", now: now
        ))
    }

    func testUpcomingWarningPolicyRejectsInvalidLevelAndMalformedValidity() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Meddelande", start: "2027-01-15T13:00:00Z", end: "", now: now
        ))
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Gul", start: "bad", end: "", now: now
        ))
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Gul", start: "2027-01-15T13:00:00Z",
            end: "2027-01-15T12:00:00Z", now: now
        ))
        XCTAssertNil(SMHIWarningNotificationPolicy.upcomingWarningFireDate(
            level: "Gul", start: "2027-01-15T13:00:00Z",
            end: "bad", now: now
        ))
    }

    func testMarineWarningAreaUsesCoastalCatchmentOnlyForSeaDistricts() {
        XCTAssertTrue(SMHIWarningNotificationPolicy.isMarineWarningArea(
            areaCode: "SWE_SEA_DISTRICTS", areaName: "Skagerrak"
        ))
        XCTAssertTrue(SMHIWarningNotificationPolicy.isMarineWarningArea(
            areaCode: "OTHER", areaName: "Västra Skagerrak"
        ))
        XCTAssertTrue(SMHIWarningNotificationPolicy.isMarineWarningArea(
            areaCode: "OTHER", areaName: "Bottenhavet"
        ))
        XCTAssertFalse(SMHIWarningNotificationPolicy.isMarineWarningArea(
            areaCode: "OTHER", areaName: "Vänern"
        ))
        XCTAssertFalse(SMHIWarningNotificationPolicy.isMarineWarningArea(
            areaCode: "OTHER", areaName: "Hudiksvall"
        ))
    }


    func testWarningGeometryMatchesPointInsidePolygonAndRejectsOutsidePoint() {
        let square: [Any] = [[
            [17.0, 61.0], [18.0, 61.0], [18.0, 62.0],
            [17.0, 62.0], [17.0, 61.0]
        ]]
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 61.5, longitude: 17.5,
            geometryType: "Polygon", coordinates: square,
            maximumDistanceMeters: 0
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 62.5, longitude: 17.5,
            geometryType: "Polygon", coordinates: square,
            maximumDistanceMeters: 0
        ))
    }

    func testWarningGeometryRespectsPolygonHoles() {
        let polygonWithHole: [Any] = [
            [
                [17.0, 61.0], [19.0, 61.0], [19.0, 63.0],
                [17.0, 63.0], [17.0, 61.0]
            ],
            [
                [17.8, 61.8], [18.2, 61.8], [18.2, 62.2],
                [17.8, 62.2], [17.8, 61.8]
            ]
        ]
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 61.4, longitude: 17.4,
            geometryType: "Polygon", coordinates: polygonWithHole,
            maximumDistanceMeters: 0
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 62.0, longitude: 18.0,
            geometryType: "Polygon", coordinates: polygonWithHole,
            maximumDistanceMeters: 0
        ))
    }

    func testWarningGeometryMatchesAnyPolygonInMultiPolygon() {
        let multiPolygon: [Any] = [
            [[
                [17.0, 61.0], [17.5, 61.0], [17.5, 61.5],
                [17.0, 61.5], [17.0, 61.0]
            ]],
            [[
                [18.0, 62.0], [18.5, 62.0], [18.5, 62.5],
                [18.0, 62.5], [18.0, 62.0]
            ]]
        ]
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 62.25, longitude: 18.25,
            geometryType: "MultiPolygon", coordinates: multiPolygon,
            maximumDistanceMeters: 0
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 61.75, longitude: 17.75,
            geometryType: "MultiPolygon", coordinates: multiPolygon,
            maximumDistanceMeters: 0
        ))
    }

    func testWarningGeometryRejectsMalformedAndUnsupportedGeometry() {
        let malformed: [Any] = [[
            [17.0, 61.0], ["invalid", 61.0], [18.0, 62.0]
        ]]
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 61.5, longitude: 17.5,
            geometryType: "Polygon", coordinates: malformed,
            maximumDistanceMeters: 100
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 61.5, longitude: 17.5,
            geometryType: "Point", coordinates: [17.5, 61.5],
            maximumDistanceMeters: 100
        ))
    }

    func testWarningGeometryUsesConfiguredCoastalCatchmentDistance() {
        let square: [Any] = [[
            [17.0, 61.0], [18.0, 61.0], [18.0, 62.0],
            [17.0, 62.0], [17.0, 61.0]
        ]]
        XCTAssertTrue(SMHIWarningGeometry.matches(
            latitude: 61.5, longitude: 18.0005,
            geometryType: "Polygon", coordinates: square,
            maximumDistanceMeters: 40
        ))
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 61.5, longitude: 18.01,
            geometryType: "Polygon", coordinates: square,
            maximumDistanceMeters: 40
        ))
    }

    func testWarningGeometryRejectsUnclosedLinearRing() {
        let unclosedRing: [Any] = [[
            [17.0, 61.0], [18.0, 61.0], [18.0, 62.0], [17.0, 62.0]
        ]]
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 61.5, longitude: 17.5,
            geometryType: "Polygon", coordinates: unclosedRing,
            maximumDistanceMeters: 100
        ))
    }

    func testWarningGeometryRejectsLinearRingWithFewerThanFourPositions() {
        let tooShortRing: [Any] = [[
            [17.0, 61.0], [18.0, 61.0], [17.0, 62.0]
        ]]
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 61.5, longitude: 17.5,
            geometryType: "Polygon", coordinates: tooShortRing,
            maximumDistanceMeters: 100
        ))
    }

    func testWarningGeometryRejectsMultiPolygonWhenAnyRingIsUnclosed() {
        let multiPolygonWithInvalidSecondRing: [Any] = [
            [[
                [17.0, 61.0], [17.5, 61.0], [17.5, 61.5],
                [17.0, 61.5], [17.0, 61.0]
            ]],
            [[
                [18.0, 62.0], [18.5, 62.0], [18.5, 62.5],
                [18.0, 62.5]
            ]]
        ]

        // A valid first polygon must not make malformed geometry partially usable.
        XCTAssertFalse(SMHIWarningGeometry.matches(
            latitude: 61.25, longitude: 17.25,
            geometryType: "MultiPolygon",
            coordinates: multiPolygonWithInvalidSecondRing,
            maximumDistanceMeters: 100
        ))
    }


    func testSMHIPayloadParserAppliesCoordinateFilterToPolygon() throws {
        let payload = #"""
        [{
          "id": "geo-1",
          "event": {"sv": "Skyfall"},
          "warningAreas": [{
            "id": "area-1",
            "approximateStart": "2027-01-01T08:00:00Z",
            "areaName": {"sv": "Testområde"},
            "warningLevel": {"sv": "Gul", "code": "YELLOW"},
            "area": {
              "type": "Feature",
              "geometry": {
                "type": "Polygon",
                "coordinates": [[[17,61],[18,61],[18,62],[17,62],[17,61]]]
              }
            }
          }]
        }]
        """#.data(using: .utf8)!

        let now = SMHIWarningNotificationPolicy.parseDate("2027-01-01T09:00:00Z")!
        let inside = try SMHIWarningPayloadParser.parse(
            payload,
            filterCoordinates: [CLLocationCoordinate2D(latitude: 61.5, longitude: 17.5)],
            now: now
        )
        let outside = try SMHIWarningPayloadParser.parse(
            payload,
            filterCoordinates: [CLLocationCoordinate2D(latitude: 59.3, longitude: 18.0)],
            now: now
        )

        XCTAssertEqual(inside.map(\.id), ["geo-1-area-1"])
        XCTAssertTrue(outside.isEmpty)
    }

    func testSMHIPayloadParserExcludesFutureWarningsWhenUpcomingIsDisabled() throws {
        let payload = #"""
        [{
          "id": "future-1",
          "event": {"sv": "Snöfall"},
          "warningAreas": [{
            "id": "area-1",
            "approximateStart": "2027-01-02T08:00:00Z",
            "areaName": {"sv": "Testområde"},
            "warningLevel": {"sv": "Orange", "code": "ORANGE"},
            "area": {
              "type": "Feature",
              "geometry": {
                "type": "Polygon",
                "coordinates": [[[17,61],[18,61],[18,62],[17,62],[17,61]]]
              }
            }
          }]
        }]
        """#.data(using: .utf8)!

        let now = SMHIWarningNotificationPolicy.parseDate("2027-01-01T09:00:00Z")!
        let withUpcoming = try SMHIWarningPayloadParser.parse(
            payload, includeUpcoming: true, now: now
        )
        let activeOnly = try SMHIWarningPayloadParser.parse(
            payload, includeUpcoming: false, now: now
        )

        XCTAssertEqual(withUpcoming.count, 1)
        XCTAssertTrue(activeOnly.isEmpty)
    }


    func testSMHIPayloadParserAppliesCoordinateFilterToMultiPolygon() throws {
        let payload = #"""
        [{
          "id": "multi-geo-1",
          "event": {"sv": "Snöfall"},
          "warningAreas": [{
            "id": "area-1",
            "approximateStart": "2027-01-01T08:00:00Z",
            "areaName": {"sv": "Flera områden"},
            "warningLevel": {"sv": "Orange", "code": "ORANGE"},
            "area": {
              "type": "Feature",
              "geometry": {
                "type": "MultiPolygon",
                "coordinates": [
                  [[[17,61],[18,61],[18,62],[17,62],[17,61]]],
                  [[[19,63],[20,63],[20,64],[19,64],[19,63]]]
                ]
              }
            }
          }]
        }]
        """#.data(using: .utf8)!

        let now = SMHIWarningNotificationPolicy.parseDate("2027-01-01T09:00:00Z")!
        let insideFirstPolygon = try SMHIWarningPayloadParser.parse(
            payload,
            filterCoordinates: [CLLocationCoordinate2D(latitude: 61.5, longitude: 17.5)],
            now: now
        )
        let insideSecondPolygon = try SMHIWarningPayloadParser.parse(
            payload,
            filterCoordinates: [CLLocationCoordinate2D(latitude: 63.5, longitude: 19.5)],
            now: now
        )
        let outsideBothPolygons = try SMHIWarningPayloadParser.parse(
            payload,
            filterCoordinates: [CLLocationCoordinate2D(latitude: 59.3, longitude: 18.0)],
            now: now
        )

        XCTAssertEqual(insideFirstPolygon.map(\.id), ["multi-geo-1-area-1"])
        XCTAssertEqual(insideSecondPolygon.map(\.id), ["multi-geo-1-area-1"])
        XCTAssertTrue(outsideBothPolygons.isEmpty)
    }



    func testSMHIPayloadParserSortsBySeverityCodeWhenSwedishLabelIsMissing() throws {
        let payload = #"""
        [{
          "id": "severity-code-1",
          "event": {"sv": "Vind"},
          "warningAreas": [
            {
              "id": "yellow",
              "approximateStart": "2027-01-01T08:00:00Z",
              "areaName": {"sv": "Gult område"},
              "warningLevel": {"sv": "Gul", "code": "YELLOW"},
              "area": {"type": "Feature", "geometry": {"type": "Polygon", "coordinates": [[[17,61],[18,61],[18,62],[17,62],[17,61]]]}}
            },
            {
              "id": "red",
              "approximateStart": "2027-01-01T08:00:00Z",
              "areaName": {"sv": "Rött område"},
              "warningLevel": {"code": "RED"},
              "area": {"type": "Feature", "geometry": {"type": "Polygon", "coordinates": [[[17,61],[18,61],[18,62],[17,62],[17,61]]]}}
            }
          ]
        }]
        """#.data(using: .utf8)!

        let now = SMHIWarningNotificationPolicy.parseDate("2027-01-01T09:00:00Z")!
        let warnings = try SMHIWarningPayloadParser.parse(payload, now: now)

        XCTAssertEqual(warnings.map(\.id), ["severity-code-1-red", "severity-code-1-yellow"])
        XCTAssertEqual(warnings.first?.severityRank, 3)
        XCTAssertEqual(warnings.first?.level, "Meddelande")
    }

    func testSMHIPayloadParserDeduplicatesAreasAndSortsBySeverity() throws {
        let payload = #"""
        [
          {
            "id": "warning-1",
            "event": {"sv": "Vind"},
            "warningAreas": [
              {
                "id": "area-1",
                "approximateStart": "2027-01-01T08:00:00Z",
                "areaName": {"sv": "Gult område"},
                "warningLevel": {"sv": "Gul", "code": "YELLOW"},
                "area": {"type": "Feature", "geometry": {"type": "Polygon", "coordinates": [[[17,61],[18,61],[18,62],[17,62],[17,61]]]}}
              },
              {
                "id": "area-1",
                "approximateStart": "2027-01-01T08:00:00Z",
                "areaName": {"sv": "Dublett"},
                "warningLevel": {"sv": "Gul", "code": "YELLOW"},
                "area": {"type": "Feature", "geometry": {"type": "Polygon", "coordinates": [[[17,61],[18,61],[18,62],[17,62],[17,61]]]}}
              },
              {
                "id": "area-2",
                "approximateStart": "2027-01-01T08:00:00Z",
                "areaName": {"sv": "Orange område"},
                "warningLevel": {"sv": "Orange", "code": "ORANGE"},
                "area": {"type": "Feature", "geometry": {"type": "Polygon", "coordinates": [[[17,61],[18,61],[18,62],[17,62],[17,61]]]}}
              },
              {
                "id": "area-3",
                "approximateStart": "2027-01-01T08:00:00Z",
                "areaName": {"sv": "Rött område"},
                "warningLevel": {"sv": "Röd", "code": "RED"},
                "area": {"type": "Feature", "geometry": {"type": "Polygon", "coordinates": [[[17,61],[18,61],[18,62],[17,62],[17,61]]]}}
              }
            ]
          }
        ]
        """#.data(using: .utf8)!

        let now = SMHIWarningNotificationPolicy.parseDate("2027-01-01T09:00:00Z")!
        let warnings = try SMHIWarningPayloadParser.parse(payload, now: now)

        XCTAssertEqual(warnings.map(\.id), ["warning-1-area-3", "warning-1-area-2", "warning-1-area-1"])
        XCTAssertEqual(warnings.map(\.level), ["Röd", "Orange", "Gul"])
        XCTAssertEqual(warnings.filter { $0.id == "warning-1-area-1" }.count, 1)
        XCTAssertEqual(warnings.last?.area, "Gult område")
    }

}
