import pathlib
import sys

path = pathlib.Path(sys.argv[1]) / "Sources/VRMKitRuntime/GLTFAssetReader.swift"
source = path.read_text()
start = source.find("            let rested = jointMatrices[Int(joints.x)]")
end = source.find("            return SIMD3(rested.x, rested.y, rested.z)")
if start < 0 or end < start:
    sys.exit(0)
lines = ["            var rested = SIMD4<Float>(repeating: 0)\n"]
for axis in "xyzw":
    lines.append(f"            let {axis}Matrix: simd_float4x4 = jointMatrices[Int(joints.{axis})]\n")
    lines.append(f"            let {axis}Rested: SIMD4<Float> = {axis}Matrix * position\n")
    lines.append(f"            rested += {axis}Rested * weights.{axis}\n")
path.chmod(0o644)
path.write_text(source[:start] + "".join(lines) + source[end:])
