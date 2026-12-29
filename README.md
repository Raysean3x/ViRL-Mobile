# ViRL Mobile

The iPhone app for IRL streaming with ViRL Toolkit.

- Connects to ViRL Toolkit on a PC with one scan, and picks the right address at home and away.
- Controls OBS on that PC: scenes, sound, stream and recording.
- Buttons you arrange yourself, with the camera and mic in use always in view.
- Takes an external camera, like a Sony A7S III with an HDMI encoder, as its video source.

## Building

Builds run on GitHub Actions (`.github/workflows/virl.yml`) and Codemagic (`codemagic.yaml`). The result is
an unsigned `ViRL-Mobile.ipa` for sideloading.

## License

ViRL Mobile is based on [Moblin](https://github.com/eerimoq/moblin) by Erik Moqvist and is used under the MIT
License. See `LICENSE`.
