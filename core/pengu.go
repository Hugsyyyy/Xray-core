package core

import "fmt"

// PenguRelease is N in the vX.Y.Z-pengu.N release this tree is built for.
// Bump it together with the tag.
const PenguRelease = 2

// PenguVersion is the version `xray version` reports: X.Y.(Z*1000+N).
//
// The PasarGuard node reads the core version with `^Xray (\d+\.\d+\.\d+)`
// and its node service only accepts vX.Y.Z, so this is how our panel tells a
// pengu build from the official one with the same X.Y.Z (and how it asks a
// node for one). Everything that talks to peers or checks config versions
// (REALITY, XHTTP x_version, min/max version) keeps using Version().
func PenguVersion() string {
	return fmt.Sprintf("%v.%v.%v", Version_x, Version_y, int(Version_z)*1000+PenguRelease)
}
