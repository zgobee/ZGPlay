# ZGPlay 0.5 – official CarPlay video test

This is an **unsigned** iPhone test IPA. A normal sideload can test the phone interface, not grant the CarPlay Video entitlement. No unofficial CarPlay scene or manual park override is used in this version. The original iPhone YouTube browser remains; YouTube is NOT sent to CarPlay by this version.

## Test
1. Install the IPA with your existing signing tool for the phone-only test. Open the bookmark icon and run the included eight-second offline color/motion and quiet audio test.
2. In the same screen, refresh the audio route. The last CarPlay scene event is recorded separately; an audio route is not proof of video authorization.
3. To test the official video interface, obtain Apple approval for com.apple.developer.carplay-video and use a matching development/distribution provisioning profile and team. Sign with CODE_SIGN_ENTITLEMENTS=CarPlay.entitlements and the correct registered bundle ID. For such a signed build, include ZGTest.mp4 as a resource before signing (the unsigned CI packages the fixture after compiling).
4. Use a supported vehicle in Park or Xcode CarPlay Simulator Standard Video Playback. Launch ZGPlay on the car and select the offline test. The system controls whether video is displayed; disconnect stops playback. If no icon appears, check the signed entitlement and host support. The app cannot determine host capability before receiving its official scene.
5. Do not enter credentials or private stream URLs into public GitHub issues. Test only content you own or have permission to play.

Apple sample: https://developer.apple.com/documentation/carplay/integrating-your-video-app-with-carplay
Entitlement: https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.carplay-video

The existing CI uses the available Xcode on macos-26-intel, with the iOS 26.4-era CarPlay API already used by this repo. Apple's current sample requires Xcode/iOS 27.3 or later. A successful compilation is not physical vehicle validation.