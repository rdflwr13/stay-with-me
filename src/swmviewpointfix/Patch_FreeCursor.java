package swmviewpointfix;

import me.zed_0xff.zombie_buddy.Patch;

@Patch(className = "viewpoint.interact.InventoryScreen", methodName = "freeCursor", isAdvice = true, strictMatch = true)
public final class Patch_FreeCursor {
    private Patch_FreeCursor() {
    }

    @Patch.OnExit
    public static void exit(@Patch.Return(readOnly = false) boolean ret) {
        if (SwmCompanion.companionTargeted()) {
            ret = false;
        }
    }
}
