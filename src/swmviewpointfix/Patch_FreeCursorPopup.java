package swmviewpointfix;

import me.zed_0xff.zombie_buddy.Patch;

@Patch(className = "viewpoint.interact.GamePopups", methodName = "freeCursor", isAdvice = true, strictMatch = true)
public final class Patch_FreeCursorPopup {
    private Patch_FreeCursorPopup() {
    }

    @Patch.OnExit
    public static void exit(@Patch.Return(readOnly = false) boolean ret) {
        if (SwmCompanion.companionTargeted()) {
            ret = false;
        }
    }
}
