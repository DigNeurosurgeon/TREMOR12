//  TremorSample.swift
//  TREMOR12
//
//  One CoreMotion device-motion sample (12 parameters plus a time stamp).

import Foundation

struct TremorSample: Sendable, Equatable {
    var roll = 0.0, yaw = 0.0, pitch = 0.0            // attitude, radians
    var rotX = 0.0, rotY = 0.0, rotZ = 0.0            // rotation rate, rad/s
    var accX = 0.0, accY = 0.0, accZ = 0.0            // user acceleration, g
    var gravX = 0.0, gravY = 0.0, gravZ = 0.0         // gravity, g
    /// Milliseconds since 1 January 2001 (reference date), as in the 2016 app and TREMOR12P.
    var timestamp2001ms = 0.0

    /// Column order of `csvRow`. NOTE: versions up to 1.1 wrote the values as roll, yaw, pitch but labelled
    /// the columns roll, pitch, yaw (swapped labels). The order of the values is unchanged here; the header now
    /// matches it (checked against gravity in the example data: column 4 follows the gravity-y tilt, i.e. it is pitch).
    static let csvHeader = "timestamp2001_ms,roll,yaw,pitch,rotX,rotY,rotZ,accX,accY,accZ,gravX,gravY,gravZ\n"

    var csvRow: String {
        let v = [timestamp2001ms, roll, yaw, pitch, rotX, rotY, rotZ, accX, accY, accZ, gravX, gravY, gravZ]
        return v.map { "\($0)" }.joined(separator: ",") + "\n"
    }
}
