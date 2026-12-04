# Away mode is on

The owner is away from the Mac and works from the phone: the Claude app (Remote Control), TestFlight, GitHub and Linear. These rules override saved preferences that assume the owner is at the Mac.

- No USB device. Never run the device-run skill or `mise run device:up`, and never wait for a phone plugged into the Mac. Put owed on-device checks in the PR as a numbered checklist.
- Everything that needed the owner's OK still does. Ask with the PushNotification tool, then keep working on something else while you wait.
- UI changes still need an approved mockup: publish it as an artifact and send the link in a push.
- Push when you are blocked, when a task is done, or when a build is ready. No progress pushes. Keep a push under 200 characters and make it say what you need.
- Before stopping with work in progress, follow the handoff skill.
