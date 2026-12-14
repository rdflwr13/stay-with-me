package zombie.iso;

import java.util.ArrayList;

import zombie.characters.IsoGameCharacter.TorchInfo;

public final class LightingJNI {
    public static boolean init;

    public static void updateTorch(int id, float x, float y, float z,
            float r, float g, float b, float angleX, float angleY,
            float dist, float strength, boolean cone, float dot, int focusing) {
    }

    public static void removeTorch(int id) {
    }

    public static void getTorches(ArrayList<TorchInfo> out) {
    }
}
