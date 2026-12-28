<p align="center">
  <img src=".github/assets/banner.png" alt="Xenia — one living world" width="800">
</p>

<p align="center">Xenia is a multiplayer 3D game for Windows and Mac.</p>

<p align="center">
  <a href="https://dl.thinkcore.io/xenia/"><img src="https://img.shields.io/badge/Download_for_Windows-1a7f37?style=for-the-badge&logo=windows&logoColor=white" alt="Download for Windows"></a>
  <a href="https://dl.thinkcore.io/xenia/"><img src="https://img.shields.io/badge/Download_for_Mac-1a7f37?style=for-the-badge&logo=apple&logoColor=white" alt="Download for Mac (Apple Silicon &amp; Intel)"></a>
</p>

<p align="center">
  Download page: <a href="https://dl.thinkcore.io/xenia/">https://dl.thinkcore.io/xenia/</a>
</p>

## How to play

### Windows

1. Click **Download for Windows** on the download page and save the zip.
2. Right-click the zip and choose **Extract All…**.
3. Open the folder and double-click **Xenia.exe**. If Windows says “Windows protected your PC”, click **More info**, then **Run anyway**.
4. In the lobby, click **PLAY** to join the shared world.
5. To play with a friend, click **INVITE** (Invite Friend). It copies the link https://dl.thinkcore.io/xenia/ for you. Send that link to your friend, and they download Xenia from it and press **PLAY** to meet you in the same world.

Download Xenia only from this page's download button. The first launch installs the game for your Windows user account. Keep launching the same **Xenia.exe** launcher; it checks for and verifies updates before starting the game, and can play the last verified version if the update service is unavailable. No administrator access is required.

### Mac (Apple Silicon & Intel)

1. Click **Download for Mac (Apple Silicon & Intel)** on the download page and open the file.
2. Drag **Xenia.app** to Applications.
3. Open **Xenia.app**. The `.dmg` download is signed and notarized by Apple, so it opens like any other app. If you have an older `.zip` download, right-click Xenia.app → Open the first time (or System Settings → Privacy & Security → Open Anyway).
4. In the lobby, click **PLAY** to join the shared world.

The Mac build is universal, so the same download runs on Apple Silicon and Intel Macs. It needs macOS 11 or later. Download Xenia only from this page's download button. The first launch installs the game for your Mac user account. Keep launching the same **Xenia.app**; it checks for and verifies signed updates automatically before starting the game, and can play the last verified version if the update service is unavailable. No administrator access is required.

<details>
<summary>For developers</summary>

The game is a Godot 4.8 project in `godot/`. Open `godot/project.godot` and press Play. Build rules are in `AGENTS.md`.

</details>

## Credits

NVIDIA SimReady Assets, CC BY 4.0 (https://huggingface.co/datasets/nvidia/simready-assets) — converted/modified GLB derivatives via codepawl/simready-glb

NVIDIA PhysicalAI-SimReady-Materials, MIT-0 (https://github.com/NVIDIA-Omniverse/PhysicalAI-SimReady-Materials) and Poly Haven, CC0 (https://polyhaven.com): concrete, asphalt, metal and wood textures, see godot/assets/surfaces/SOURCES.txt

Music on the in-game radio: about 500 songs under CC BY 2.5 to 4.0 or in the public domain, each credited in radio/CREDITS.md. Hosts' voices: Kokoro text to speech, Apache 2.0
