# Native 60: real 60 fps, every frame real

- Native 60: the game itself now runs at 60. Every frame is a real game frame, with no generated in-between frames, so there is no flicker. Tested on a fanless M1 MacBook Air: native 1080p held 60 for a 26-minute drive with the Mac hot.
- The launcher picks the best setting for your Mac on first start: Native 1080p 60 on base chips, 1440p on Pro chips, 4K on Max and Ultra chips. You can change it at any time.
- The picture shape now matches your screen on first start: 16:10 fills MacBook screens (no black bars), 16:9 for iMacs and monitors, 21:9 and 32:9 for ultrawides.
- Smooth 60 (frame generation), 30 fps and 60 + frame generation 120 are still there, under Advanced graphics, marked experimental. The 120 option needs a 120 Hz screen.
- If the game crashes, the launcher offers to send a crash report. It only includes your Mac model, macOS version, game settings and the end of the game log, with your name, folders and network details removed. "See exactly what will be sent" shows you the file first, and you submit it yourself on GitHub.
- Faster game code: lean float math, direct calls and a speed profile built from real driving.
- Fixed: the game could drop to slow motion or jump between 30 and 60 after switching away from it.
- Your saves and controls are kept. If you used High, Balanced or Performance, you are moved once to native 60 for your Mac.

Made with Claude (Anthropic), Gemini Neon (Google) and Astra (OpenAI GPT).
