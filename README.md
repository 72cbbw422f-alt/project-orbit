# Project Orbit

A clean build repository for a native SwiftUI weather application.

## Build

The project uses XcodeGen and GitHub Actions on a GitHub-hosted macOS runner. Pushes to `main` and `feature/frost-notification-audit` run the iOS simulator test suite and a Release build for generic iOS devices. The current workflow validates source and build integrity; it does not package or distribute an IPA. XCTest result bundles are uploaded for troubleshooting when available.

## Weather data and privacy

The app requests location permission on the device and sends the resulting coordinates to the Open-Meteo forecast API to retrieve local weather. The app displays the generic label "Din plats"; it does not reverse-geocode coordinates into a town or locality.

Open-Meteo's free API is intended for non-commercial use and requires attribution under CC BY 4.0. See https://open-meteo.com/ for its terms and attribution requirements.

## Installation

The current CI workflow does not produce an installable iPhone package. Physical-device testing requires a separately signed build with a valid Apple development identity and provisioning profile. A successful simulator test and generic device build do not prove notification delivery or background execution on a physical iPhone.

## Repository scope

This repository contains a clean source snapshot only. It intentionally does not include the original development history, old build artifacts, local configuration, credentials, or personal location data.
