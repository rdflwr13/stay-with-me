package swmviewpointfix;

import me.zed_0xff.zombie_buddy.Patch;

@Patch(className = "zombie.characters.IsoZombie", methodName = "damageSheetRope", isAdvice = true, strictMatch = true)
public final class Patch_SheetRope {
    public static volatile boolean bound;

    private Patch_SheetRope() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This Object self) {
        if (!bound) {
            bound = true;
            System.out.println("[SWM Viewpoint Fix] sheet-rope damage patch active");
        }
        return SwmCompanion.isCompanion(self);
    }
}
