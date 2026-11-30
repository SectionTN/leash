import Testing

@testable import LeashCore

struct SystemVolumeTests {
    let volume = SystemVolume()

    @Test func systemFoldersAreSealed() {
        #expect(volume.isSealed("/usr/sbin/mDNSResponder"))
        #expect(volume.isSealed("/usr/libexec/nsurlsessiond"))
        #expect(volume.isSealed("/System/Library/PrivateFrameworks/ApplePushService.framework/apsd"))
        #expect(volume.isSealed("/bin/ls"))
        #expect(volume.isSealed("/sbin/ping"))
        #expect(volume.isSealed("/System/Library/CachesExtra/tool"))
    }

    @Test func firmlinkedFoldersAreNotSealed() {
        #expect(!volume.isSealed("/usr/local/bin/curl"))
        #expect(!volume.isSealed("/usr/libexec/cups/backend/vendor"))
        #expect(!volume.isSealed("/usr/share/snmp/tool"))
        #expect(!volume.isSealed("/System/Library/Caches/tool"))
        #expect(!volume.isSealed("/System/Library/AssetsV2/com_apple_MobileAsset/tool"))
        #expect(!volume.isSealed("/System/Library/Speech/tool"))
        #expect(!volume.isSealed("/System/Library/CoreServices/CoreTypes.bundle/Contents/Library/tool"))
        #expect(!volume.isSealed("/System/Volumes/Data/Users/me/tool"))
    }

    @Test func caseDoesNotSlipPastAFirmlink() {
        #expect(!volume.isSealed("/USR/LOCAL/bin/curl"))
        #expect(!volume.isSealed("/system/volumes/data/Users/me/tool"))
    }

    @Test func dataVolumeAndOddPathsAreNotSealed() {
        #expect(!volume.isSealed("/Users/me/.local/bin/tool"))
        #expect(!volume.isSealed("/Library/Apple/usr/bin/tool"))
        #expect(!volume.isSealed("/Applications/Tool.app/Contents/MacOS/Tool"))
        #expect(!volume.isSealed("usr/bin/tool"))
        #expect(!volume.isSealed("/usr/bin/../local/bin/tool"))
        #expect(!volume.isSealed("/usr/bin/./tool"))
        #expect(!volume.isSealed("/usr//local/bin/tool"))
        #expect(!volume.isSealed("/usr"))
        #expect(!volume.isSealed(""))
    }

    @Test func firmlinksFromTheFileAreAddedToTheKnownOnes() {
        let newer = SystemVolume(
            firmlinks: "/System/Library/NewThing\tSystem/Library/NewThing\n\n/usr/local\tusr/local\n")
        #expect(!newer.isSealed("/System/Library/NewThing/tool"))
        #expect(!newer.isSealed("/usr/local/bin/curl"))
        #expect(newer.isSealed("/usr/bin/curl"))
    }

    @Test func unreadableSignatureFallsBackToTheSealedVolume() {
        let daemon = ProcessSnapshot.kernel(
            path: "/usr/libexec/nsurlsessiond", signingIdentifier: "com.apple.nsurlsessiond", signedByApple: nil,
            volume: volume)
        #expect(appKey(for: daemon) == .signed(team: "apple", identifier: "com.apple.nsurlsessiond"))
        let claude = ProcessSnapshot.kernel(
            path: "/Users/me/.local/share/claude/versions/2.1.333", signingIdentifier: "com.anthropic.claude-code",
            signedByApple: nil, volume: volume)
        #expect(appKey(for: claude) == .identifier("com.anthropic.claude-code"))
    }

    @Test func signatureCheckOutranksThePath() {
        let copied = ProcessSnapshot.kernel(
            path: "/Users/me/bin/curl", signingIdentifier: "com.apple.curl", signedByApple: true, volume: volume)
        #expect(appKey(for: copied) == .signed(team: "apple", identifier: "com.apple.curl"))
        let failed = ProcessSnapshot.kernel(
            path: "/usr/sbin/mDNSResponder", signingIdentifier: "com.apple.mDNSResponder", signedByApple: false,
            volume: volume)
        #expect(appKey(for: failed) == .identifier("com.apple.mDNSResponder"))
        #expect(!AppleBasics.essentials.contains(appKey(for: failed)))
    }

    @Test func kernelSnapshotWithoutAnIdentifierIsNeverApple() {
        for signedByApple in [true, false, nil] as [Bool?] {
            let unnamed = ProcessSnapshot.kernel(
                path: "/usr/libexec/tool", signingIdentifier: nil, signedByApple: signedByApple, volume: volume)
            #expect(unnamed.signer == .unverified)
            #expect(appKey(for: unnamed) == .named("tool"))
        }
    }

    @Test func spoofedAppleIdentifierOutsideTheSealedVolumeIsNotEssential() {
        let spoof = ProcessSnapshot.kernel(
            path: "/Users/me/.local/bin/mDNSResponder", signingIdentifier: "com.apple.mDNSResponder",
            signedByApple: nil, volume: volume)
        #expect(appKey(for: spoof) == .identifier("com.apple.mDNSResponder"))
        #expect(!AppleBasics.essentials.contains(appKey(for: spoof)))
        let cups = ProcessSnapshot.kernel(
            path: "/usr/libexec/cups/backend/mdns", signingIdentifier: "com.apple.mDNSResponder", signedByApple: nil,
            volume: volume)
        #expect(!AppleBasics.essentials.contains(appKey(for: cups)))
    }
}
