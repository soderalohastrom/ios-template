# Convex Database Setup Guide

This guide will walk you through setting up your Convex backend database to receive and store Speech-to-Text data from your iOS app.

## Prerequisites

- Node.js and npm installed
- A Convex account (free at https://www.convex.dev)

## Step 1: Initialize Convex Backend

Your project already has the basic Convex files configured. Now you need to deploy it:

```bash
cd /path/to/your/voice_input_stt_ios_app
npx convex dev
```

This command will:
1. Prompt you to create a Convex account (if you don't have one)
2. Create a new project 
3. Deploy your functions to Convex
4. Generate a deployment URL

## Step 2: Get Your Deployment URL

After running `npx convex dev`, you'll see output like:

```
✅ Serving functions on https://your-app-name-123.convex.cloud
```

Copy this URL - this is your deployment URL.

## Step 3: Update iOS App Configuration

1. Open `SimpleIOSApp/Config.swift`
2. Replace the placeholder URL with your actual deployment URL:

```swift
static let convexDeploymentURL = "https://your-app-name-123.convex.cloud"
```

## Step 4: Database Schema

Your Convex database will automatically create the `stt_texts` table with this schema:

```typescript
{
  _id: string,           // Auto-generated unique ID
  text: string,          // The transcribed speech text
  timestamp: number,     // When the speech was recorded (milliseconds)
  deviceId: string,      // Unique device identifier
  sessionId: string,     // App session ID
  createdAt: number,     // When the record was created (milliseconds)
}
```

## Step 5: Available Functions

### Mutations (Write Operations)
- `sttText:addSTTText` - Adds new speech-to-text data

### Queries (Read Operations)
- `sttText:getRecentSTTTexts` - Gets recent STT texts (default: 50)
- `sttText:getSTTTextsBySession` - Gets STT texts for a specific session

## Step 6: View Your Data

1. Open the Convex dashboard at https://dashboard.convex.dev
2. Select your project
3. Go to the "Data" tab
4. You'll see your `stt_texts` table with all the transcribed text

## How It Works

1. **User speaks** into the iOS app
2. **Speech-to-Text** converts audio to text
3. **iOS app** sends text to Convex via `addSTTText` mutation
4. **Convex** stores the data and can trigger other functions
5. **Your other app** can query this data for categorization/processing

## Integration with Other Apps

Since your STT data is now in Convex, you can easily:

- Query it from web apps (React, Vue, etc.)
- Process it with Node.js scripts
- Trigger categorization functions automatically
- Set up real-time subscriptions for live updates

## Example: Triggering Categorization

You can extend the `addSTTText` mutation to automatically trigger categorization:

```typescript
export const addSTTText = mutation({
  args: { /* ... */ },
  handler: async (ctx, args) => {
    // Insert the STT text
    const result = await ctx.db.insert("stt_texts", { /* ... */ });
    
    // Trigger categorization (example)
    await ctx.runMutation("categorizer:categorizeText", {
      textId: result,
      text: args.text
    });
    
    return result;
  },
});
```

## Troubleshooting

### Common Issues

1. **"ConvexManager not initialized"** - Make sure you've updated `Config.swift` with your real deployment URL

2. **Network errors** - Ensure your iOS device/simulator has internet access

3. **Authentication errors** - This setup uses public access. For production, consider adding authentication

### Debug Mode

The app includes debug logging. Check the Xcode console for messages like:
- "Successfully sent transcription to Convex"
- "Failed to send transcription to Convex"

## Production Considerations

For production deployment:

1. **Authentication**: Add user authentication with Auth0 or similar
2. **Rate Limiting**: Consider implementing rate limits
3. **Data Retention**: Set up data cleanup policies
4. **Environment Variables**: Use different Convex projects for dev/prod

## Next Steps

1. Run `npx convex dev` to get your deployment URL
2. Update `Config.swift` with the URL
3. Build and run your iOS app
4. Speak into the app and check the Convex dashboard to see your data!

The STT text will now automatically sync to your Convex database, ready for processing by your categorization system.