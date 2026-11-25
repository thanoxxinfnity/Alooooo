# Myraa AI Companion — Godot 4.3 (Android, 60 FPS)

3D autonomous AI friend: Sketchfab avatars, Google TTS voices + lip-sync, active-ragdoll touch physics,
proactive brain with persistent history/memory, Chrome/YouTube/notes actions.

## Open the project
* **Godot 4.3** or **CHoMU Engine** (Godot-based): *Import* -> pick `project.godot` in this folder.
  In CHoMU's project manager scroll down to the project list / "Import" entry and choose this folder.
* First launch shows Settings > API: enter Base URL, API key, Model (use *Fetch models*).

## Project layout
```
project.godot  default_bus_layout.tres  Main.tscn  icon.svg
scripts/ Main · ModelManager · PhysicsAvatarController · TTSAndLipSync
         BrainManager · APIClient · AndroidActions · HistoryAndSettingsUI
models/female/  (female_1.glb, female_2.glb — optional, also loadable from user://)
```
No `.glb` present -> a rigged procedural avatar (skeleton + ragdoll + blendshape-like face) is used.

## Your Sketchfab slots
| Slot | Sketchfab model | File |
|---|---|---|
| Female 1 | anime-bikini-girl-3d-character-model-5c5dd1d4d8f34198b8b13014576c01fb | `female_1.glb` |
| Female 2 | airi-akizuki-model-contains-rigging-95b2e90868104c668b2ea53c6e3e030b | `female_2.glb` |

Download the `.glb` from Sketchfab, then on the phone: **Setup > Avatar > Scan Downloads** (or *Pick .glb file*),
choose "Save as Female 1/2 slot". Or copy to `res://models/female/` before exporting.

## Android export checklist
1. Project > Install Android Build Template (Gradle build) — needed for the manifest `<queries>`.
2. Export preset (Android): Renderer stays **mobile** (Vulkan); if a device misbehaves set
   `rendering/renderer/rendering_method.mobile` to `gl_compatibility`. Architectures: **arm64-v8a** only.
3. Permissions: `RECORD_AUDIO`, `INTERNET`, `READ_EXTERNAL_STORAGE`
   (Android 13+: `READ_MEDIA_IMAGES` is NOT enough for `.glb` — enable `MANAGE_EXTERNAL_STORAGE`
   *or* use **Scan Downloads / Pick file** after granting "All files access" in Android app settings).
4. `android/build/AndroidManifest.xml` — inside `<manifest>` (Android 11-15 package visibility):
```xml
<queries>
  <intent><action android:name="android.intent.action.TTS_SERVICE" /></intent>
  <package android:name="com.android.chrome" />
  <package android:name="com.google.android.tts" />
  <package android:name="com.google.android.youtube" />
  <intent>
    <action android:name="android.intent.action.VIEW" />
    <data android:scheme="https" />
  </intent>
  <intent>
    <action android:name="android.intent.action.VIEW" />
    <data android:scheme="googlechrome" />
  </intent>
</queries>
```
5. Audio: `audio/driver/enable_input=true` (already set). Buses: `Master`, `VoiceBus` (spectrum analyser),
   `Mic` (muted, AudioEffectRecord) — also created in code if the layout is missing.
6. On the phone install/enable **Speech Services by Google** and download `hi-IN` / `en-IN` voices
   (Android Settings > Text-to-speech). Pick preset voices in Setup > Voice (use *Test voice*; the
   Google voice-id -> gender mapping is a best-effort heuristic and can be overridden per preset).

## Runtime files (user://)
`myra_config.json` · `chat_history.json` · `long_term_memory.json` · `myra_notes.txt` · `models/{female,male}/`

## LLM tag protocol
Reply starts with `[neutral|happy|thinking|angry|shy|surprised]`; optional
`[ACTION:OPEN_CHROME|q]`, `[ACTION:OPEN_YOUTUBE|q]`, `[ACTION:SAVE_NOTE|text]`, `[MEMORY:fact]`.
All tags are stripped before display/TTS.

## Not verified yet
Written without an editor/device in the authoring environment: run it once in the editor (check the
Output panel) and then on the Vivo T5x. Sketchfab downloads need your own API token.
