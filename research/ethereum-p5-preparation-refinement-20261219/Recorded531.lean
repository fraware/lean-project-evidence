import Lease531
open Lease531
-- release
theorem trace0 : run .absent [(⟨2,93859592866704,512⟩,0),(⟨2,93859592866704,512⟩,3),(⟨2,93859592866704,512⟩,4),(⟨2,93859592866704,512⟩,1),(⟨2,93859592866704,512⟩,2),(⟨2,93859592866704,512⟩,5)] = some .freed := by decide +kernel
#print axioms trace0
-- tree-1
theorem trace1 : run .absent [(⟨2,3084128,512⟩,0),(⟨2,3084128,512⟩,1),(⟨2,3084128,512⟩,2),(⟨2,3084128,512⟩,3),(⟨2,3084128,512⟩,4),(⟨2,3084128,512⟩,5)] = some .freed := by decide +kernel
#print axioms trace1
-- tree-11
theorem trace2 : run .absent [(⟨2,3084592,512⟩,0),(⟨2,3084592,512⟩,1),(⟨2,3084592,512⟩,2),(⟨2,3084592,512⟩,3),(⟨2,3084592,512⟩,4),(⟨2,3084592,512⟩,5)] = some .freed := by decide +kernel
#print axioms trace2
-- tree-37
theorem trace3 : run .absent [(⟨2,3083104,512⟩,0),(⟨2,3083104,512⟩,1),(⟨2,3083104,512⟩,2),(⟨2,3083104,512⟩,3),(⟨2,3083104,512⟩,4),(⟨2,3083104,512⟩,5)] = some .freed := by decide +kernel
#print axioms trace3
-- stacked-1
theorem trace4 : run .absent [(⟨2,3084128,512⟩,0),(⟨2,3084128,512⟩,1),(⟨2,3084128,512⟩,2),(⟨2,3084128,512⟩,3),(⟨2,3084128,512⟩,4),(⟨2,3084128,512⟩,5)] = some .freed := by decide +kernel
#print axioms trace4
-- stacked-11
theorem trace5 : run .absent [(⟨2,3084592,512⟩,0),(⟨2,3084592,512⟩,1),(⟨2,3084592,512⟩,2),(⟨2,3084592,512⟩,3),(⟨2,3084592,512⟩,4),(⟨2,3084592,512⟩,5)] = some .freed := by decide +kernel
#print axioms trace5
-- stacked-37
theorem trace6 : run .absent [(⟨2,3083104,512⟩,0),(⟨2,3083104,512⟩,1),(⟨2,3083104,512⟩,2),(⟨2,3083104,512⟩,3),(⟨2,3083104,512⟩,4),(⟨2,3083104,512⟩,5)] = some .freed := by decide +kernel
#print axioms trace6
