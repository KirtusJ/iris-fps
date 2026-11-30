# Bunny hopping in Weir

A fast jump should buy a useful landing. One player might spend speed to cut inside a pillar, another might widen the arc to carry more speed into the next jump. The camera must also be available to aim while the feet keep travelling. This playtest separates those three decisions.

## What the runners contribute

**phoon and Carmac, Counter-Strike: Source.** phoon’s *too much for zblock* puts hopping in a combat setting. That makes it a reference for how much attention a player can give an opponent while crossing a room. Carmac’s 2:50.71 on *bhop_monster_jam*, published by the SourceJump community, supplies a different reference with a course and a finish time. I used the film descriptions and the published time. Neither supplies a verified input trace or a sensitivity setting for Iris. For the combat case the question is whether the player can release the strafe, look at a target and still reach the landing. [phoon’s film](https://www.youtube.com/watch?v=lnGig2RfTAs) · [SourceJump’s Carmac run](https://www.youtube.com/watch?v=35VY_-InevA)

**Mjau=) and neko, timed course play.** On the same Normal board for *bhop_sourcejump*, Mjau=) finished in 1:30.19 with 137 jumps, 442 strafes and 85.3% reported sync. Neko finished in 1:38.08 with 149 jumps, 503 strafes and 89.2% sync. A scoring system that rewarded the highest sync or the most strafes would place those two runs in the wrong order. The figures also cannot tell us where the 7.89 seconds were won. In Weir, record the landing and split first, then use input measures to explain an attempt. [Course results](https://bhop.pro/maps/bhop_sourcejump)

**Mjau=) on a longer route.** The 10:17.23 Normal run on *bhop_aamu2_u1* gives a reason to keep splits. The sector from the third to the fourth checkpoint took 3:48.16, about 37% of the entire run. A single peak-speed reading gives no indication which part deserves practice. In an expedition run, use the same two landmarks every time and retain the split even when the overall time improves. [Course and checkpoint times](https://bhop.pro/maps/bhop_aamu2_u1)

**topoviygus and fykseN, Counter-Strike 1.6 Kreedz.** The official *bhop_its_2caves* history puts their runs 0.44 seconds apart over more than five minutes. KZ-Rush independently lists the 5:23.92 mark for topoviygus and distinguishes server runs by air-acceleration setting. The archives give different listing dates. The comparable facts here are course, runner, rules category and finish time. Kreedz also grades landings against timing and takeoff speed and tracks streaks. The timing window in Weir is deliberately forgiving. Repeating a route cleanly at speed should still distinguish stronger movement. [Official history](https://kreedz.com/record/bhop_its_2caves) · [KZ-Rush course](https://kz-rush.com/en/maps/cs16/bhop_its_2caves) · [Kreedz measurement definitions](https://kreedz.com/news/2807-introducing-automated-bhop-statistics-on-record-pages)

**ropz, short-course precision.** The *kz_bkz_egyptbhop* history preserves his 13.40-second run from March 2016. A short course gives a complementary test to *2caves*. If two attempts differ at a single corner, it should be possible to reset to the same approach and find out why. For Weir that means holding the takeoff constant and changing one action in the air. [Course record history](https://kreedz.com/record/kz_bkz_egyptbhop)

**DeX, VQ3 DeFRaG.** In his 2012 interview, DeX describes using saved positions to rehearse parts of a map that gave him trouble. The 2021 World Cup shows how narrow the margins could be. In round seven, [fps]S finished the VQ3 course in 44.536 seconds and DeX in 44.656. The organizers scored CPM separately. The Weir test borrows DeX’s practice method. Each comparison begins at the same position with the same approach. The Quake times and physics constants stay with their ruleset. [DeX interview](https://esreality.com/?a=longpost&id=2357861&page=1) · [World Cup round results](https://dfwc.q3df.org/comp/dfwc2021/)

**quadrazid and the Half-Life 21 team.** Their 20:41 Hard run is particularly instructive about rehearsal. The team reports 317 segments, 249 shorter than five seconds. The release also documents its jump scripts and restoration of older movement behavior. Segment practice can expose a difficult transition. Human consistency needs a continuous pass with ordinary controls. Our scripted Weir runs measure what the controller permits. Human precision and enjoyment need a player at the keyboard. [Runners’ account and rules](https://forums.sourceruns.org/t/half-life-segmented-in-20-minutes-41-seconds/2077)

## What transfers to the controller

The SourceRuns GoldSrc guide describes releasing forward, pressing a side key and turning the mouse the same way. KZ-Rush works through how that action changes velocity frame by frame. Chong’s analysis treats directional gain and turning as related problems with different optimal inputs. A player can turn sharply enough to sacrifice exit speed. That tradeoff is worth keeping in Iris. [SourceRuns technique](https://wiki.sourceruns.org/Bunnyhopping.html) · [KZ-Rush strafe physics](https://kz-rush.com/en/page/strafe-physics) · [Half-Life Physics Reference](https://www.jwchong.com/hl/strafing)

Valve’s public Half-Life and Source code measure existing speed along the requested direction before applying air acceleration. Quake III also uses directional projection in its active acceleration path. Half-Life’s jump handler includes its own speed-limiting behavior, and Quake III has its own jump-held logic. These are separate engines and rulesets. SDK 2013 is a source for the mechanism, not a reconstruction of phoon’s server. [Half-Life movement](https://github.com/ValveSoftware/halflife/blob/0fc8913c542d6ba129ca8bede1505e7d2e8b4b4b/pm_shared/pm_shared.c#L1279) · [Source movement](https://github.com/ValveSoftware/source-sdk-2013/blob/7191ecc418e28974de8be3a863eebb16b974a7ef/src/game/shared/gamemovement.cpp#L1705) · [Quake III movement](https://github.com/id-Software/Quake-III-Arena/blob/dbe4ddb10315479fc00086f08e25d968b4b43c49/code/game/bg_pmove.c#L240)

Iris applies a bounded impulse along the side key while the player actively strafes in the air. A fixed view fills the available speed in that direction. A sweep rotates the requested direction and can keep adding speed through a bend. Letting go preserves the world-space velocity. The straight-link gain of 0.4 m/s, straight ceiling of 6.2 m/s, total ceiling of 7.4 m/s and 120 ms input window are Weir tuning choices. The runner archives establish no universal values for these settings.

## Physics results

Two Windows Vulkan launches of Weir ran the same inputs through O3DE and PhysX. The table gives the observed range across the two runs. The west-channel floor was clear on both landing lines. Displacement is measured from takeoff. The last two rows cover two jumps.

| Flight input | Exit speed (m/s) | Rightward travel (m) | Forward travel (m) |
| --- | ---: | ---: | ---: |
| Turn the view while coasting | 5.00 | 0.00 | 4.33 |
| Hold D with a fixed view | 5.55 | 1.61–1.62 | 4.33 |
| Hold D and turn left | 5.34 | 1.03–1.06 | 4.52–4.60 |
| Hold D and turn right | 5.92–5.94 | 2.72–2.75 | 3.47–3.53 |
| Switch to A and turn left in the same jump | 4.96 | 0.73–0.82 | 4.22–4.38 |
| Link two bends with the view held during the coast | 4.93 | 4.49–4.61 | 7.35–7.39 |
| Link two bends and set up the return during the coast | 7.40 | 5.73–5.85 | 8.36–8.38 |

The matched turn moved farther across the channel and less far north than the opposite sweep. A gate on one line would reward a different input than a gate on the other. The two-jump pair was especially sensitive to the direction of the second strafe relative to travel. The release interval let the player prepare that angle while carrying the existing line.

The straight-chain run measured 5.0, 5.4, 5.8, 6.2 and 6.2 m/s in succession. Holding Space gave one takeoff. Hopping in place and pushing into a wall each produced zero forward travel. The expedition also passed all 18 route checks. Strafe log IDs are `strafes-1796031867` and `strafes-1796031888`, straight-chain log `hops-1796031750`, and expedition log `suit-weir-1796031602`. The two strafe launches requested 60 and 30 FPS respectively. Their actual frame rates were not instrumented. Two scripted runs describe repeatability in this scene. They do not establish a human skill distribution.

## Repeating the comparison

From the repository, run `python tools/air_scene.py prepare ../weir-strafes --strafes`, then build and launch that disposable project. The game log ends the test with `STRAFE_SCENE_COMPLETE`. Each row records the trial, median horizontal PhysX speed during the final coast, rightward and forward displacement since the first launch, and flight time for the last jump. The fixture checks the velocity against capsule displacement. Only setup repositions the player. Mouse, direction and jump actions use the game’s input bus.

Every trial starts in the west channel at walking pace. In the one-jump trials the player releases W, supplies the selected input and releases the strafe before touchdown. The main sweep runs at 75 degrees per second. In the two-jump trials the player turns right on the first hop and left on the next. In one trial the player additionally turns the view right by 35 degrees during the coast between bends. Both receive the same second jump and left sweep. That comparison separates route preparation from tapping Space.

For a manual pass, choose a seam for the takeoff and a landmark for the landing. First look to the side with W released. Then repeat with D and a right sweep. On the return, coast, look into the turn and press A as the left sweep starts. Record the sector time, landing offset, and whether the first unaided shot after the landing hit the chosen placeholder. Keep the sensitivity and physical mouse DPI with that attempt if known. An input fixture has no physical mouse DPI or human aim score.
