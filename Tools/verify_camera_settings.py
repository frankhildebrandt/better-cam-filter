#!/usr/bin/env python3
"""Build and run controller regressions outside the app's preferences domain."""

import os
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory


def main():
    root = Path(__file__).resolve().parents[1]
    binary = root / "build" / "camera-settings-regression"
    binary.parent.mkdir(parents=True, exist_ok=True)
    sources = sorted((root / "Shared").rglob("*.swift"))
    sources += sorted((root / "App" / "Camera").glob("*.swift"))
    sources += sorted((root / "Backgrounds").glob("*.swift"))
    sources += [root / "App" / name for name in (
        "CameraModel.swift", "CameraSceneModel.swift", "BackgroundLibraryModel.swift",
        "BackgroundModel.swift", "SegmentationSettingsModel.swift",
    )]
    sources.append(root / "Tests" / "CustomModelFixture.swift")
    sources += [root / "Tools" / name for name in (
        "VerifyCameraSettings.swift", "VerifyBackgroundSettings.swift", "VerifyCameraScenes.swift",
        "VerifyCapturePolicies.swift", "VerifyModelManagement.swift", "VerifyStageCamera.swift",
        "VerifyRoomLearning.swift",
    )]
    subprocess.run(
        ["xcrun", "swiftc", "-O", "-whole-module-optimization", "-swift-version", "6", "-parse-as-library",
         *map(str, sources), "-o", str(binary)],
        cwd=root, check=True, timeout=180,
    )
    with TemporaryDirectory() as home:
        subprocess.run([str(binary)], cwd=root, check=True, timeout=30,
                       env={**os.environ, "CFFIXED_USER_HOME": home})


if __name__ == "__main__":
    main()
