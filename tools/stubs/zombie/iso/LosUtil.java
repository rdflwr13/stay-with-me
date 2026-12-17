package zombie.iso;

public class LosUtil {
    public enum TestResults {
        Clear,
        ClearThroughOpenDoor,
        ClearThroughWindow,
        ClearThroughClosedDoor,
        Blocked
    }

    public static TestResults lineClear(IsoCell cell, int x0, int y0, int z0, int x1, int y1, int z1, boolean bIgnoreDoors) {
        return TestResults.Clear;
    }
}
