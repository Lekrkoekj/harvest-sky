import * as rm from "https://deno.land/x/remapper@4.2.3/src/mod.ts"
import * as bundleInfo from '../bundleinfo.json' with { type: 'json' }
import { SetMaterialProperty } from "https://deno.land/x/remapper@4.2.3/src/internals/mod.ts";

const pipeline = await rm.createPipeline({ bundleInfo })

const bundle = rm.loadBundle(bundleInfo)
const materials = bundle.materials
const prefabs = bundle.prefabs

// ----------- { SCRIPT } -----------

async function doMap(file: rm.DIFFICULTY_NAME, chromaOnly: boolean = false) {
    const map = await rm.readDifficultyV3(pipeline, file);

    if (!chromaOnly) map.require("Vivify", true);
    map.suggest("Chroma", true);
    if (!chromaOnly) map.require("Noodle Extensions", true);

    /// ---- { FUNCTIONS } -----
    function getEventColor(event: rm.LightEvent): rm.ColorVec {
        if (event.chromaColor) {
            const c = event.chromaColor
            return [c[0], c[1], c[2], (c[3] ?? 1) * event.floatValue];
        }// If the event has a Chroma color, return that.
        else { // Otherwise get the regular event color
            if (event.value == 5) {
                const c = map.difficultyInfo.unsafeCustomData?._envColorLeft; // Get left color from map.
                return c ? [c.r, c.g, c.b, (c.a ?? 1) * event.floatValue] : [0, 0, 0, 0]; // Convert it into a rm.ColorVec. If no color is set in the difficulty, return black. If no alpha, return alpha 1.
            }
            if (event.value == 1) {
                const c = map.difficultyInfo.unsafeCustomData?._envColorRight; // Get right color from map.
                return c ? [c.r, c.g, c.b, (c.a ?? 1) * event.floatValue] : [0, 0, 0, 0]; // Convert it into a rm.ColorVec. If no color is set in the difficulty, return black. If no alpha, return alpha 1.
            }
            if (event.value == 9) {
                const c = map.difficultyInfo.unsafeCustomData?._envColorWhite; // Get white color from map.
                return c ? [c.r, c.g, c.b, (c.a ?? 1) * event.floatValue] : [0, 0, 0, 0]; // Convert it into a rm.ColorVec. If no color is set in the difficulty, return black. If no alpha, return alpha 1.
            }
            else return [0, 0, 0, 0]
        }
    }

    // No lightID means the event targets every light of that type
    function targetsLight(event: rm.LightEvent, id: number) {
        if (event.lightID === undefined) return true;
        return [event.lightID].flat().includes(id);
    }

    // Speeds the fireflies up to `strength`x every `every` beats from start to end (inclusive), easing back to 1x.
    function fireflyPulses(start: number, end: number, every: number, strength = 3, duration = every * 0.75, easing: rm.EASE = 'easeOutCubic') {
        for (let i = 0; start + i * every <= end + 0.0001; i++) {
            rm.setAnimatorProperty(map, start + i * every, environment.id!, [
                { id: 'FireflySpeed', type: 'Float', value: [[strength, 0], [1, 1, easing]] }
            ], duration);
            materials.fireflies.set(map, { _Brightness: [[10 + strength * 3, 0], [10, 1, easing]] }, start + i * every, duration);
        }
    }

    // Current _MaskSize of each glistening strip, so it's only set when it actually changes
    const stripMaskSize = [0.2, 0.2];
    const stripMaskCenter = [-0.15, -0.15];

    // Light from the lasers and glistening strips on the cave rocks. Grouped per beat so every beat only needs one material change
    const rockLights = new Map<number, Record<string, rm.ColorVec>>();
    function lightRocks(beat: number, property: string, value: rm.ColorVec) {
        const values = rockLights.get(beat) ?? {};
        values[property] = value;
        rockLights.set(beat, values);
    }

    // Off event widens the mask to full size, any other event moves the mask center with the brightness (0 = -0.15, 1 = 1.15)
    function glisteningMask(event: rm.LightEvent, material: typeof materials.glisteningstrip1, strip: number) {
        const values: Parameters<typeof material.set>[1] = {};

        const size = event.value == 0 ? 1.5 : 0.2;
        if (stripMaskSize[strip] != size) {
            values._MaskSize = size;
            stripMaskSize[strip] = size;
        }

        if (event.value != 0) {
            const brightness = Math.min(Math.max(getEventColor(event)[3] ?? 1, 0), 1);
            stripMaskCenter[strip] = -0.15 + brightness * 1.3;
            values._MaskCenter = [0.5, stripMaskCenter[strip], 0, 0];
        }

        if (Object.keys(values).length > 0) {
            material.set(map, values, event.beat);
            lightRocks(event.beat, `_Strip${strip + 1}Mask`, [stripMaskCenter[strip], stripMaskSize[strip], 0, 0]);
        }
    }

    /// ---- { ENVIRONMENT } -----
    if (!chromaOnly) {
        rm.environmentRemoval(map, [
            "RailingFull",
            "RailingCurveF",
            "LeftRail",
            "RightRail",
            "PlayersPlace",
            "Clouds",
            "Waterfall",
            "Mountains",
            "Smoke",
            "Rain",
            "LightRailingSegment",
            "BottomPairLasers",
            "LeftFarRail",
            "RightFarRail",
            "Sun",
            "Moon"
        ], "Contains");
        rm.environment(map, "Smoke", "Contains").scale = [10, 10, 10]
    }

    // Vivify rendering setup and prefabs
    let environment: ReturnType<typeof prefabs.environment.instantiate>;
    if (!chromaOnly) {
        rm.setRenderingSettings(map, {
            qualitySettings: {
                realtimeReflectionProbes: rm.BOOLEAN.True,
                shadows: rm.SHADOWS.HardOnly,
                shadowDistance: 64,
                shadowResolution: rm.SHADOW_RESOLUTION.High,
                softParticles: rm.BOOLEAN.True,
            },
            beat: 0
        })

        rm.setCameraProperty(map, 0, { depthTextureMode: ['Depth'] })

        rm.setGlobalProperty(map, 0, [
            { id: "_TrackLaneYPosition", type: "Float", value: 0 },
            { id: "_MoonDim", type: "Float", value: 1 } // Moonlight on the mountain, 1 = off
        ])

        environment = prefabs.environment.instantiate(map, 0);
        prefabs.skybox.instantiate(map, 0);

        // Reflection probe for the WaterMirror material: the player's head, mirrored below the water (y = -0.4)
        prefabs.watermirrorprobe.instantiate(map, { beat: 0, track: 'waterMirrorProbe' });
        rm.animateTrack(map, {
            track: 'waterMirrorProbe',
            duration: 99999,
            animation: {
                position: ['baseHeadPosition', [1, -1, 1, 'opMul'], [0, -0.8, 0, 'opAdd']]
            }
        });

        prefabs.stars.instantiate(map, 0);
        prefabs.laserl1.instantiate(map, 0);
        prefabs.laserl2.instantiate(map, 0);
        prefabs.laserl3.instantiate(map, 0);
        prefabs.laserr1.instantiate(map, 0);
        prefabs.laserr2.instantiate(map, 0);
        prefabs.laserr3.instantiate(map, 0);
    }

    if (!chromaOnly) {
        rm.environment(map, {
            id: "s.[0]PillarL",
            lookupMethod: "EndsWith",
            "localRotation": [
                60,
                90,
                -50
            ],
            "localPosition": [
                -9.5,
                2.5,
                -11.5
            ]
        })
    }

    // Cave laser speed setup
    if (!chromaOnly) {
        materials.laserl1.set(map, { _Speed: 0 }, 0);
        materials.laserl2.set(map, { _Speed: 0 }, 0);
        materials.laserl3.set(map, { _Speed: 0 }, 0);
        materials.laserr1.set(map, { _Speed: 0 }, 0);
        materials.laserr2.set(map, { _Speed: 0 }, 0);
        materials.laserr3.set(map, { _Speed: 0 }, 0);
        materials.rock.set(map, { _LaserSpeedL: 0, _LaserSpeedR: 0 }, 0);
    }

    // Cave laser color setup
    if (!chromaOnly) {
        materials.laserl1.set(map, { _Color: [0, 0, 0, 0] }, 0);
        materials.laserl2.set(map, { _Color: [0, 0, 0, 0] }, 0);
        materials.laserl3.set(map, { _Color: [0, 0, 0, 0] }, 0);
        materials.laserr1.set(map, { _Color: [0, 0, 0, 0] }, 0);
        materials.laserr2.set(map, { _Color: [0, 0, 0, 0] }, 0);
        materials.laserr3.set(map, { _Color: [0, 0, 0, 0] }, 0);
        materials.rock.set(map, {
            _LaserL1Color: [0, 0, 0, 0],
            _LaserL2Color: [0, 0, 0, 0],
            _LaserL3Color: [0, 0, 0, 0],
            _LaserR1Color: [0, 0, 0, 0],
            _LaserR2Color: [0, 0, 0, 0],
            _LaserR3Color: [0, 0, 0, 0],
        }, 0);
    }

    // Cave ores brightness setup
    if (!chromaOnly) {
        materials.orel1.set(map, { _Brightness: 0 }, 0);
        materials.orel2.set(map, { _Brightness: 0 }, 0);
        materials.orel3.set(map, { _Brightness: 0 }, 0);
        materials.orel4.set(map, { _Brightness: 0 }, 0);
        materials.orel5.set(map, { _Brightness: 0 }, 0);
        materials.orel6.set(map, { _Brightness: 0 }, 0);
        materials.orel7.set(map, { _Brightness: 0 }, 0);
        materials.orel8.set(map, { _Brightness: 0 }, 0);
        materials.orel9.set(map, { _Brightness: 0 }, 0);
        materials.orer1.set(map, { _Brightness: 0 }, 0);
        materials.orer2.set(map, { _Brightness: 0 }, 0);
        materials.orer3.set(map, { _Brightness: 0 }, 0);
        materials.orer4.set(map, { _Brightness: 0 }, 0);
        materials.orer5.set(map, { _Brightness: 0 }, 0);
        materials.orer6.set(map, { _Brightness: 0 }, 0);
        materials.orer7.set(map, { _Brightness: 0 }, 0);
        materials.orer8.set(map, { _Brightness: 0 }, 0);
        materials.orer9.set(map, { _Brightness: 0 }, 0);
    }

    // Material to LightId mapping
    if (!chromaOnly) map.lightEvents.forEach(event => {
        // Left lasers
        if (event.type == 1 && targetsLight(event, 1)) {
            materials.laserl1.set(map, { _Color: getEventColor(event) }, event.beat);
            lightRocks(event.beat, '_LaserL1Color', getEventColor(event));
        }
        if (event.type == 6 && targetsLight(event, 1)) {
            materials.laserl2.set(map, { _Color: getEventColor(event) }, event.beat);
            lightRocks(event.beat, '_LaserL2Color', getEventColor(event));
        }
        if (event.type == 7 && targetsLight(event, 1)) {
            materials.laserl3.set(map, { _Color: getEventColor(event) }, event.beat);
            lightRocks(event.beat, '_LaserL3Color', getEventColor(event));
        }

        // Right lasers
        if (event.type == 1 && targetsLight(event, 2)) {
            materials.laserr1.set(map, { _Color: getEventColor(event) }, event.beat);
            lightRocks(event.beat, '_LaserR1Color', getEventColor(event));
        }
        if (event.type == 6 && targetsLight(event, 2)) {
            materials.laserr2.set(map, { _Color: getEventColor(event) }, event.beat);
            lightRocks(event.beat, '_LaserR2Color', getEventColor(event));
        }
        if (event.type == 7 && targetsLight(event, 2)) {
            materials.laserr3.set(map, { _Color: getEventColor(event) }, event.beat);
            lightRocks(event.beat, '_LaserR3Color', getEventColor(event));
        }

        // Left ores
        if (event.type == 10 && targetsLight(event, 1)) materials.orel1.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 10 && targetsLight(event, 2)) materials.orel2.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 10 && targetsLight(event, 3)) materials.orel3.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 10 && targetsLight(event, 4)) materials.orel4.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 10 && targetsLight(event, 5)) materials.orel5.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 10 && targetsLight(event, 6)) materials.orel6.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 10 && targetsLight(event, 7)) materials.orel7.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 10 && targetsLight(event, 8)) materials.orel8.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 10 && targetsLight(event, 9)) materials.orel9.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);

        // Right ores
        if (event.type == 11 && targetsLight(event, 1)) materials.orer1.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 11 && targetsLight(event, 2)) materials.orer2.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 11 && targetsLight(event, 3)) materials.orer3.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 11 && targetsLight(event, 4)) materials.orer4.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 11 && targetsLight(event, 5)) materials.orer5.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 11 && targetsLight(event, 6)) materials.orer6.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 11 && targetsLight(event, 7)) materials.orer7.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 11 && targetsLight(event, 8)) materials.orer8.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);
        if (event.type == 11 && targetsLight(event, 9)) materials.orer9.set(map, { _Brightness: getEventColor(event)[3] }, event.beat);

        // Stars, mountain mist and moonlight
        if(event.type == 4) {
            const brightness = getEventColor(event)[3] ?? 0;
            materials.stars.set(map, {_Brightness: brightness * 3}, event.beat) // x3 because _Brightness at 3 is 100%
            materials.mountainmist.set(map, {_MistOpacity: Math.min(Math.max(brightness, 0.25), 1)}, event.beat) // Never below 0.25 so the mist does not fully disappear
            rm.setGlobalProperty(map, event.beat, [{ id: "_MoonDim", type: "Float", value: 1 - Math.min(Math.max(brightness, 0), 1) }]) // The moonlight follows the stars
        }

        // Sunbeams
        if(event.type == 2 || event.type == 3) {
            let brightness = getEventColor(event)[3] ?? 1;
            brightness *= 10;
            const color = getEventColor(event);
            event.chromaColor = [color[0], color[1], color[2], brightness];
        }

        // Glistening Strips
        if(event.type == 0) {
            // Map event color and brightness to color/brightness of strips
            if(targetsLight(event, 1)) {
                materials.glisteningstrip1.set(map, {_Color: getEventColor(event), _Brightness: getEventColor(event)[3]}, event.beat);
                lightRocks(event.beat, '_Strip1Color', getEventColor(event));
            }
            if(targetsLight(event, 2)) {
                materials.glisteningstrip2.set(map, {_Color: getEventColor(event), _Brightness: getEventColor(event)[3]}, event.beat);
                lightRocks(event.beat, '_Strip2Color', getEventColor(event));
            }
            // Map event brightness to mask center. Off event changes mask size to full size, On event changes mask size back to smaller size.
            if(targetsLight(event, 3)) glisteningMask(event, materials.glisteningstrip1, 0);
            if(targetsLight(event, 4)) glisteningMask(event, materials.glisteningstrip2, 1);
        }
    })

    if (!chromaOnly) rockLights.forEach((values, beat) => materials.rock.set(map, values, beat));

    // Map laser speed events to laser material speed value
    if (!chromaOnly) map.laserSpeedEvents.forEach(event => {
        if (event.type == 12) {
            const speed = event.value * 2;
            materials.laserl1.set(map, { _Speed: speed }, event.beat);
            materials.laserl2.set(map, { _Speed: speed }, event.beat);
            materials.laserl3.set(map, { _Speed: speed }, event.beat);
            materials.rock.set(map, { _LaserSpeedL: speed }, event.beat);
        }
        if (event.type == 13) {
            const speed = event.value;
            materials.laserr1.set(map, { _Speed: speed }, event.beat);
            materials.laserr2.set(map, { _Speed: speed }, event.beat);
            materials.laserr3.set(map, { _Speed: speed }, event.beat);
            materials.rock.set(map, { _LaserSpeedR: speed }, event.beat);
        }
    })

    // Sunbeams positioning
    if(!chromaOnly) {
        rm.environment(map, {
            id: "TunnelRotatingLasersPair (4)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })
        rm.environment(map, {
            id: "TunnelRotatingLasersPair (5)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })

        rm.environment(map, {
            id: "TunnelRotatingLasersPair (6)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })

        rm.environment(map, {
            id: "TunnelRotatingLasersPair (7)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })

        rm.environment(map, {
            id: "TunnelRotatingLasersPair (8)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })

        rm.environment(map, {
            id: "TunnelRotatingLasersPair (9)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })

        rm.environment(map, {
            id: "TunnelRotatingLasersPair (10)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })

        rm.environment(map, {
            id: "TunnelRotatingLasersPair (11)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })
        rm.environment(map, {
            id: "TunnelRotatingLasersPair (12)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })
        rm.environment(map, {
            id: "TunnelRotatingLasersPair (13)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })
        rm.environment(map, {
            id: "TunnelRotatingLasersPair (14)",
            lookupMethod: "EndsWith",
            track: "sunbeams"
        })
        rm.animateTrack(map, {
            track: "sunbeams",
            animation: {
                localPosition: [
                    [0, 0, 450, 0]
                ],
                localRotation: [
                    [90, 0, 0, 0]
                ],
                scale: [
                    [50, 0.1, 1, 0]
                ]
            }
        })
    }

    /// ---- { EVENTS } -----

    // Firefly pulses
    if (!chromaOnly) {
        fireflyPulses(165, 227, 1, 5) // Chorus 2
        fireflyPulses(228, 228, 1, 8, 1.5)// Chorus 2 end
        fireflyPulses(236, 243, 1, 3) // underscores Verse
        fireflyPulses(252, 259, 1, 3) // underscores Verse
        fireflyPulses(292, 292, 1, 7, 2) // Chorus 3 beginning
        fireflyPulses(296, 296, 1, 7, 2) // Chorus 3 beginning
        fireflyPulses(300, 356, 1, 7) // Chorus 3
        fireflyPulses(420, 420, 1, 9, 2) // Chorus 4 beginning
        fireflyPulses(424, 424, 1, 9, 2) // Chorus 4 beginning
        fireflyPulses(428, 473, 1, 9) // Chorus 4
        fireflyPulses(474, 474, 1, 10, 4) // Chorus 4 end
    }

    // Assign all notes to a track
    if(!chromaOnly) map.allNotes.forEach(note => {
        note.track.add("allNotes")
    })

    // Apply custom note prefab to all notes
    if(!chromaOnly) rm.assignObjectPrefab(map, {
        colorNotes: {
            track: "allNotes",
            asset: prefabs.customnote.path,
            debrisAsset: prefabs.customnotedebris.path,
            anyDirectionAsset: prefabs.customnotedot.path
        },
        chainHeads: {
            track: "allNotes",
            asset: prefabs.customchain.path,
            debrisAsset: prefabs.customchaindebris.path
        },
        chainLinks: {
            track: "allNotes",
            asset: prefabs.customchainlink.path,
            debrisAsset: prefabs.customchainlinkdebris.path
        }
    })
}

await Promise.all([
    doMap('ExpertPlusStandard'),
    doMap('ExpertStandard'),
    doMap('HardStandard'),
    doMap('NormalStandard'),
    doMap('EasyStandard'),
    doMap('ExpertPlusLawless', true),
    doMap('ExpertLawless', true),
    doMap('HardLawless', true),
    doMap('NormalLawless', true),
    doMap('EasyLawless', true),
])

// ----------- { OUTPUT } -----------

pipeline.export({
    outputDirectory: '../OutputMaps/harvest sky'
})
