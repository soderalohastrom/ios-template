# GEMINI.md

## Project Overview

This is a voice-to-text iOS application named "HuiHui" that integrates with a Convex backend for thought tracking. The app captures speech input, converts it to text using iOS Speech Recognition, and stores the results in a Convex database with rich metadata including session context, Hawaiian cultural zones, and AI-powered emotional analysis.

The application is built using Swift and UIKit, and it communicates with the Convex backend via HTTP requests.

## Core Architecture

### Key Components

-   **ViewController.swift**: The main UI controller that handles speech recognition and user interaction.
-   **ConvexManager.swift**: Manages all API communication with the Convex backend, including mutations and queries.
-   **Config.swift**: Handles configuration management, with different settings for debug and production environments.
-   **Info.plist**: Contains the necessary permissions for microphone and speech recognition access.

### Data Flow

1.  The user taps the microphone button to start speech recognition.
2.  The app displays the real-time transcription in the UI.
3.  When the speech recognition is complete, the final transcription is sent to the Convex backend via the `thoughts:addThought` mutation.
4.  The Convex backend processes the transcription, performing AI analysis to determine emotional context and Hawaiian zones.
5.  The app can optionally verify the submission by fetching the recent thoughts from the backend.

## Building and Running

To build and run the project, you will need Xcode and the iOS SDK.

1.  **Open the project in Xcode:**
    ```bash
    open HuiHuiManao.xcworkspace
    ```

2.  **Build the project:**
    You can build the project from the command line using `xcodebuild`:
    ```bash
    xcodebuild -workspace HuiHuiManao.xcworkspace -scheme HuiHuiManao -destination 'platform=iOS Simulator,name=iPhone 15' build
    ```

3.  **Run the app:**
    You can run the app on the iOS Simulator or a physical device directly from Xcode.

## Development Conventions

### Convex Backend

-   The development Convex backend URL is `https://flexible-cat-284.convex.cloud`.
-   The core Convex functions used by the app are:
    -   `thoughtsCore.addThought`: Stores a new thought with session context and the raw transcript.
    -   `thoughtsCore.getProcessed`: Retrieves processed thoughts with AI analysis results.

### Session Management

-   The app uses auto-generated session IDs with relative positioning and device context.
-   Wake words ("HuiHui" to start, "Pau" to chunk, and "Pau Hana" to end) are planned for a future milestone.

### Permissions

The app requires the following permissions:

-   **NSMicrophoneUsageDescription**: "This app needs access to the microphone for speech-to-text functionality."
-   **NSSpeechRecognitionUsageDescription**: "This app needs access to speech recognition to convert your voice to text."
-   **NSLocationWhenInUseUsageDescription**: "This app uses location to provide context for your voice recordings, helping to optimize audio processing based on your environment (optional)."
