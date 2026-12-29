package swmperfdev;

import me.zed_0xff.zombie_buddy.Patch;
import se.krka.kahlua.vm.JavaFunction;
import se.krka.kahlua.vm.LuaClosure;

@Patch(className = "se.krka.kahlua.vm.Coroutine", methodName = "pushNewCallFrame", isAdvice = true)
public final class Patch_CoroutinePush {
    private Patch_CoroutinePush() {
    }

    @Patch.OnEnter
    public static void enter(@Patch.Argument(0) LuaClosure closure, @Patch.Argument(1) JavaFunction javaFunction) {
        SwmPerfProf.onPush(closure, javaFunction);
    }
}
