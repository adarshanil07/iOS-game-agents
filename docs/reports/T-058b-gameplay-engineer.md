# T-058b Taper rendering (gameplay-engineer)
Rendering follows `drivableEdges`: RoadRibbon gets a point at the taper end and per-point edge offsets; asphalt, deck, parapets, kerbs and the right-edge solid line use them; joinedRibbons compares a's lane width with b's start edge width (mitred joint, no wedge); JunctionClipper takes per-side edges for tapered surfaces (untapered path unchanged, work bound test still passes).
Untapered r1s1 (tapers stripped) = 372,147 vertices, hash a83e2aa03f10c682 (now a real test). Screenshots in docs/reports/screens/T-058-drop{1,2}{,-high,-approach}.png (drop2-approach not taken; inside and high are).

## Lane links at the drops (item 4, reported, not fixed)
Measured with RoadGraph.pose (end of road A lane vs start of linked road B lane), via a throwaway test:
rt08 l0->rt09 l0 3.67 m, l1->l1 3.65, l2->l2 3.65, l3->l2 0.28, l4->l2 3.67; rt14 l0->rt15 l0 1.83, l1->l1 1.82, l2->l1 1.83.
TrafficDirector.despawn hops `car.road/lane` to `successors().first` and the pose is recomputed from the lane centre next tick, with no smoothing (only lane changes interpolate). So a car on most lanes steps sideways 3.65 m (drop 1) or 1.8 m (drop 2) in one tick. Not seen in screenshots (8 s sampling cannot catch a one-tick hop); the evidence is the measured geometry and the code path. Fix is in the lane links (rt08 lanes 0,1,2 should link rt09 -1,0,1 i.e. outer lanes end/merge) or a lateral ease after a hop (GameCore, other owner).

## Visual notes
Kerbs and edge lines angle in smoothly; no gap or floating kerb at either joint. Pre-existing, not changed: the opposing carriageway beside drop 1 starts in a square-ended wide quad (visible in drop1-high); a short light-grey kerb/line sliver sits on the left edge inside drop 1 and 2 (slip road).
