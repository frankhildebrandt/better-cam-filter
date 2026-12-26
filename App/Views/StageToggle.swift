import SwiftUI

/// Shows video apps the HyprAvatar stage instead of the webcam. The main window, the settings and the menu bar share it.
struct StageToggle: View {
    @ObservedObject var camera: CameraModel

    var body: some View {
        Toggle("HyprAvatar-Bühne als Kamera", isOn: $camera.showsStage)
            .help("Video-Apps sehen die Bühne statt deines Kamerabilds")
    }
}
