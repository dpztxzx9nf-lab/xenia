package main

import _ "embed"

// Public verification key only. The signing key is held outside the repository.
//
//go:embed update-public-key.txt
var embeddedPublicKey []byte
