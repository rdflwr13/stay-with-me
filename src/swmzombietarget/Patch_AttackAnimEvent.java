package swmzombietarget;

import me.zed_0xff.zombie_buddy.Patch;
import zombie.characters.IsoGameCharacter;
import zombie.characters.IsoZombie;
import zombie.core.skinnedmodel.advancedanimation.AnimEvent;

@Patch(className = "zombie.ai.states.AttackState", methodName = "animEvent", isAdvice = true)
public final class Patch_AttackAnimEvent {
    public static volatile boolean bound;

    private Patch_AttackAnimEvent() {
    }

    @Patch.OnEnter
    public static void enter(@Patch.Argument(0) IsoGameCharacter owner, @Patch.Argument(3) AnimEvent event) {
        if (!(owner instanceof IsoZombie) || event == null) {
            return;
        }
        if (!"AttackCollisionCheck".equalsIgnoreCase(event.eventName)) {
            return;
        }
        IsoZombie z = (IsoZombie) owner;
        IsoZombie companion = SwmZombieTarget.resolveCompanion();
        if (companion == null || z.getTarget() != companion) {
            return;
        }
        if (!companion.hasHitReaction()) {
            companion.setHitReaction("BiteDefended");
        }
        if (!bound) {
            bound = true;
            System.out.println(SwmZombieTarget.PREFIX + "patch active on zombie.ai.states.AttackState.animEvent");
        }
    }
}
