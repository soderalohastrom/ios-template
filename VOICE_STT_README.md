# Voice Input STT iOS App

A simple iOS application with Speech-to-Text (STT) functionality that allows users to speak into their device and see the transcribed text in real-time.

## Features

- **Voice Recording**: Tap the microphone button to start/stop recording
- **Real-time Transcription**: See your speech converted to text as you speak
- **Clean UI**: Simple, intuitive interface with visual feedback
- **Text Management**: Clear button to reset the text area
- **Permission Handling**: Automatic requests for microphone and speech recognition permissions

## Requirements

- iOS 15.0+
- Xcode 14.0+
- Physical device (Speech recognition requires actual microphone input)

## Permissions

The app requires two permissions:
- **Microphone Access**: To capture audio input
- **Speech Recognition**: To convert speech to text

These permissions are automatically requested when the app launches.

## How to Use

1. Launch the app
2. Grant permissions when prompted
3. Tap the blue microphone button to start recording
4. Speak clearly into your device
5. Watch your speech appear as text in real-time
6. Tap the red stop button to end recording
7. Use "Clear Text" to reset the text area

## Technical Implementation

- Uses iOS `Speech` framework for speech recognition
- Uses `AVFoundation` for audio capture
- Programmatic UI with Auto Layout constraints
- Real-time speech-to-text conversion with partial results
- Proper audio session management

## Building and Running

1. Generate the Xcode project:
   ```bash
   xcodegen generate
   ```

2. Open in Xcode:
   ```bash
   open SimpleIOSApp.xcodeproj
   ```

3. Select a physical device (required for microphone access)
4. Build and run (⌘R)

## Notes

- Speech recognition works best in quiet environments
- The app supports English (US) by default
- Real-time transcription may show partial results that get refined as you continue speaking
- Always test on a physical device as the iOS Simulator doesn't have microphone access

## UI Components

The app features:
- **Title**: "Voice to Text" header
- **Instructions**: Helpful guidance text
- **Record Button**: Large circular microphone button (🎤) that changes to stop button (⏹) when recording
- **Status Label**: Shows current recording state
- **Text View**: Large scrollable area displaying transcribed text
- **Clear Button**: Resets the text area

## Customization

You can easily customize:
- Supported languages by changing the `SFSpeechRecognizer` locale
- UI colors and styling in the component setup
- Button sizes and layouts through Auto Layout constraints
- Text formatting and display options