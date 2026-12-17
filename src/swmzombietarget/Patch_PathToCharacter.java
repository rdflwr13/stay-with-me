package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoZombie;
import zombie.pathfind.PathFindBehavior2;

@Patch(className = "zombie.pathfind.PathFindBehavior2", methodName = "pathToCharacter", isAdvice = true)
public final class Patch_PathToCharacter {
    public static volatile boolean bound;

    private Patch_PathToCharacter() {
    }

    @Patch.OnEnter(skipOn = true)
    public static boolean enter(@Patch.This PathFindBehavior2 self, @Patch.Argument(0) IsoGameCharacter target) {
        if (self == null || !(target instanceof IsoZombie)) {
            return false;
        }
        IsoZombie companion = SwmZombieTarget.resolveCompanion();
        if (companion == null || target != companion) {
            return false;
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.pathfind.PathFindBehavior2.pathToCharacter (companion target)");
        }
        self.pathToLocationF(target.getX(), target.getY(), target.getZ());
        return true;
    }
}
