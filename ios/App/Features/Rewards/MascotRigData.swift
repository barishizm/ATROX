// Written by tools/mascot/build_rig.py. Do not edit by hand.
import CoreGraphics

extension MascotRig {
    static let all: [MascotPose: MascotRig] = [
        .welcome: MascotRig(
            body: "RigWelcomeBody", aspect: 1.5000,
            parts: [
                .eyeL: Sprite(image: "RigWelcomeEyeL", frame: CGRect(x: 0.4727, y: 0.4453, width: 0.0638, height: 0.0996)),
                .eyeR: Sprite(image: "RigWelcomeEyeR", frame: CGRect(x: 0.6497, y: 0.4062, width: 0.0729, height: 0.0938)),
                .mouth: Sprite(image: "RigWelcomeMouth", frame: CGRect(x: 0.5625, y: 0.4883, width: 0.0768, height: 0.0645))
            ]
        ),
        .happy: MascotRig(
            body: "RigHappyBody", aspect: 1.2733,
            parts: [
                .eyeL: Sprite(image: "RigHappyEyeL", frame: CGRect(x: 0.3726, y: 0.4084, width: 0.1274, height: 0.1051)),
                .eyeR: Sprite(image: "RigHappyEyeR", frame: CGRect(x: 0.6061, y: 0.3574, width: 0.1132, height: 0.0901)),
                .mouth: Sprite(image: "RigHappyMouth", frame: CGRect(x: 0.5024, y: 0.4595, width: 0.1368, height: 0.1441)),
                .accent: Sprite(image: "RigHappyAccent", frame: CGRect(x: 0.7759, y: 0.1051, width: 0.1981, height: 0.3123))
            ]
        ),
        .excited: MascotRig(
            body: "RigExcitedBody", aspect: 1.2733,
            parts: [
                .eyeL: Sprite(image: "RigExcitedEyeL", frame: CGRect(x: 0.4434, y: 0.3544, width: 0.1203, height: 0.1592)),
                .eyeR: Sprite(image: "RigExcitedEyeR", frame: CGRect(x: 0.6651, y: 0.3183, width: 0.1014, height: 0.1441)),
                .mouth: Sprite(image: "RigExcitedMouth", frame: CGRect(x: 0.5825, y: 0.4294, width: 0.1014, height: 0.1261)),
                .accent: Sprite(image: "RigExcitedAccent", frame: CGRect(x: 0.7618, y: 0.0841, width: 0.1863, height: 0.2553))
            ]
        ),
        .eat: MascotRig(
            body: "RigEatBody", aspect: 1.0702,
            parts: [
                .eyeL: Sprite(image: "RigEatEyeL", frame: CGRect(x: 0.4141, y: 0.3763, width: 0.1375, height: 0.0753)),
                .eyeR: Sprite(image: "RigEatEyeR", frame: CGRect(x: 0.6438, y: 0.3411, width: 0.1203, height: 0.0719)),
                .mouth: Sprite(image: "RigEatMouth", frame: CGRect(x: 0.5625, y: 0.4298, width: 0.1000, height: 0.0769)),
                .prop: Sprite(image: "RigEatProp", frame: CGRect(x: 0.6094, y: 0.4699, width: 0.1594, height: 0.1957))
            ]
        ),
        .flex: MascotRig(
            body: "RigFlexBody", aspect: 1.2144,
            parts: [
                .eyeL: Sprite(image: "RigFlexEyeL", frame: CGRect(x: 0.4047, y: 0.4269, width: 0.0750, height: 0.0949)),
                .eyeR: Sprite(image: "RigFlexEyeR", frame: CGRect(x: 0.6078, y: 0.3795, width: 0.0938, height: 0.0930)),
                .mouth: Sprite(image: "RigFlexMouth", frame: CGRect(x: 0.4969, y: 0.4744, width: 0.1187, height: 0.1176)),
                .accent: Sprite(image: "RigFlexAccent", frame: CGRect(x: 0.7844, y: 0.1670, width: 0.1828, height: 0.2049))
            ]
        ),
        .lift: MascotRig(
            body: "RigLiftBody", aspect: 1.1490,
            parts: [
                .eyeL: Sprite(image: "RigLiftEyeL", frame: CGRect(x: 0.3891, y: 0.3842, width: 0.0750, height: 0.0808)),
                .eyeR: Sprite(image: "RigLiftEyeR", frame: CGRect(x: 0.5906, y: 0.3250, width: 0.0813, height: 0.0736)),
                .mouth: Sprite(image: "RigLiftMouth", frame: CGRect(x: 0.4953, y: 0.3968, width: 0.0906, height: 0.0682)),
                .arm: Sprite(image: "RigLiftArm", frame: CGRect(x: 0.6734, y: 0.0700, width: 0.2938, height: 0.3752))
            ]
        ),
        .sleep: MascotRig(
            body: "RigSleepBody", aspect: 1.2403,
            parts: [
                .eyeL: Sprite(image: "RigSleepEyeL", frame: CGRect(x: 0.4344, y: 0.4671, width: 0.1297, height: 0.0756)),
                .eyeR: Sprite(image: "RigSleepEyeR", frame: CGRect(x: 0.6453, y: 0.4186, width: 0.1141, height: 0.0814))
            ]
        ),
        .streak: MascotRig(
            body: "RigStreakBody", aspect: 1.0224,
            parts: [
                .flame: Sprite(image: "RigStreakFlame", frame: CGRect(x: 0.3609, y: 0.2492, width: 0.5844, height: 0.7141)),
                .eyeL: Sprite(image: "RigStreakEyeL", frame: CGRect(x: 0.3859, y: 0.3307, width: 0.0859, height: 0.0767)),
                .eyeR: Sprite(image: "RigStreakEyeR", frame: CGRect(x: 0.5828, y: 0.2875, width: 0.0828, height: 0.0783)),
                .mouth: Sprite(image: "RigStreakMouth", frame: CGRect(x: 0.4719, y: 0.3562, width: 0.1344, height: 0.1230)),
                .accent: Sprite(image: "RigStreakAccent", frame: CGRect(x: 0.7109, y: 0.0335, width: 0.2188, height: 0.2141))
            ]
        ),
        .trophy: MascotRig(
            body: "RigTrophyBody", aspect: 0.7234,
            parts: [
                .eyeL: Sprite(image: "RigTrophyEyeL", frame: CGRect(x: 0.3974, y: 0.4031, width: 0.1512, height: 0.0688)),
                .eyeR: Sprite(image: "RigTrophyEyeR", frame: CGRect(x: 0.6501, y: 0.3797, width: 0.1274, height: 0.0516)),
                .mouth: Sprite(image: "RigTrophyMouth", frame: CGRect(x: 0.5400, y: 0.4328, width: 0.1598, height: 0.1234))
            ]
        ),
        .water: MascotRig(
            body: "RigWaterBody", aspect: 1.0423,
            parts: [
                .eyeL: Sprite(image: "RigWaterEyeL", frame: CGRect(x: 0.3953, y: 0.3876, width: 0.1391, height: 0.0749)),
                .eyeR: Sprite(image: "RigWaterEyeR", frame: CGRect(x: 0.6453, y: 0.3567, width: 0.1297, height: 0.0635)),
                .accent: Sprite(image: "RigWaterAccent", frame: CGRect(x: 0.8359, y: 0.2752, width: 0.0875, height: 0.1156))
            ]
        ),
        .worried: MascotRig(
            body: "RigWorriedBody", aspect: 1.0356,
            parts: [
                .eyeL: Sprite(image: "RigWorriedEyeL", frame: CGRect(x: 0.4094, y: 0.4061, width: 0.1078, height: 0.1133)),
                .eyeR: Sprite(image: "RigWorriedEyeR", frame: CGRect(x: 0.6281, y: 0.3803, width: 0.1031, height: 0.1117)),
                .browL: Sprite(image: "RigWorriedBrowL", frame: CGRect(x: 0.4016, y: 0.3398, width: 0.0969, height: 0.0825)),
                .browR: Sprite(image: "RigWorriedBrowR", frame: CGRect(x: 0.6203, y: 0.3236, width: 0.0984, height: 0.0631)),
                .mouth: Sprite(image: "RigWorriedMouth", frame: CGRect(x: 0.5391, y: 0.4822, width: 0.0969, height: 0.0453))
            ]
        ),
        .cool: MascotRig(
            body: "RigCoolBody", aspect: 1.2733,
            parts: [
                .accent: Sprite(image: "RigCoolAccent", frame: CGRect(x: 0.7877, y: 0.1712, width: 0.1368, height: 0.2222))
            ]
        )
    ]
}
