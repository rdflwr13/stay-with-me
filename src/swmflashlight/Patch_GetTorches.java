package swmflashlight;

import java.util.ArrayList;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter.TorchInfo;

@Patch(className = "zombie.iso.LightingJNI", methodName = "getTorches", isAdvice = true)
public final class Patch_GetTorches {
    private Patch_GetTorches() {
    }

    @Patch.OnExit
    public static void exit(@Patch.Argument(0) ArrayList<TorchInfo> out) {
        ZombieTorch.appendTo(out);
    }
}
