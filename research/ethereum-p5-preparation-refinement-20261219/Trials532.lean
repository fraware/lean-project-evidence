import Borrow532
open Borrow532
set_option maxRecDepth 8192
set_option maxHeartbeats 4000000
-- release.log
def trial0 : List Event := [.alloc 94104910300800 512,
  .alloc 94104910301328 512,
  .borrow 0 94104910300800 512 0,
  .borrow 1 94104910301328 512 1,
  .borrow 0 94104910300800 512 2,
  .borrow 1 94104910301328 512 3,
  .finish 1 3,
  .finish 1 1,
  .finish 0 0,
  .finish 0 2,
  .free 1 94104910301328 512,
  .alloc 94104910301328 512,
  .borrow 2 94104910301328 512 4,
  .finish 2 4,
  .free 2 94104910301328 512,
  .free 0 94104910300800 512]
theorem accepted0 : (exec empty trial0).isSome = true := by decide +kernel
#print axioms accepted0
-- stacked-1.log
def trial1 : List Event := [.alloc 1559632 512,
  .alloc 3036896 512,
  .borrow 0 1559632 512 0,
  .borrow 1 3036896 512 1,
  .borrow 0 1559632 512 2,
  .borrow 1 3036896 512 3,
  .finish 1 1,
  .finish 0 0,
  .finish 0 2,
  .finish 1 3,
  .free 1 3036896 512,
  .alloc 4661232 512,
  .borrow 2 4661232 512 4,
  .finish 2 4,
  .free 2 4661232 512,
  .free 0 1559632 512]
theorem accepted1 : (exec empty trial1).isSome = true := by decide +kernel
#print axioms accepted1
-- stacked-11.log
def trial2 : List Event := [.alloc 1558224 512,
  .alloc 3033952 512,
  .borrow 0 1558224 512 0,
  .borrow 1 3033952 512 1,
  .borrow 0 1558224 512 2,
  .borrow 1 3033952 512 3,
  .finish 0 2,
  .finish 1 1,
  .finish 1 3,
  .finish 0 0,
  .free 1 3033952 512,
  .alloc 4657728 512,
  .borrow 2 4657728 512 4,
  .finish 2 4,
  .free 2 4657728 512,
  .free 0 1558224 512]
theorem accepted2 : (exec empty trial2).isSome = true := by decide +kernel
#print axioms accepted2
-- stacked-37.log
def trial3 : List Event := [.alloc 1558576 512,
  .alloc 3037056 512,
  .borrow 0 1558576 512 0,
  .borrow 1 3037056 512 1,
  .borrow 0 1558576 512 2,
  .borrow 1 3037056 512 3,
  .finish 1 1,
  .finish 0 0,
  .finish 0 2,
  .finish 1 3,
  .free 1 3037056 512,
  .alloc 3037056 512,
  .borrow 2 3037056 512 4,
  .finish 2 4,
  .free 2 3037056 512,
  .free 0 1558576 512]
theorem accepted3 : (exec empty trial3).isSome = true := by decide +kernel
#print axioms accepted3
-- tree-1.log
def trial4 : List Event := [.alloc 1559632 512,
  .alloc 3036896 512,
  .borrow 0 1559632 512 0,
  .borrow 1 3036896 512 1,
  .borrow 0 1559632 512 2,
  .borrow 1 3036896 512 3,
  .finish 1 1,
  .finish 0 0,
  .finish 0 2,
  .finish 1 3,
  .free 1 3036896 512,
  .alloc 4661232 512,
  .borrow 2 4661232 512 4,
  .finish 2 4,
  .free 2 4661232 512,
  .free 0 1559632 512]
theorem accepted4 : (exec empty trial4).isSome = true := by decide +kernel
#print axioms accepted4
-- tree-11.log
def trial5 : List Event := [.alloc 1558224 512,
  .alloc 3033952 512,
  .borrow 0 1558224 512 0,
  .borrow 1 3033952 512 1,
  .borrow 0 1558224 512 2,
  .borrow 1 3033952 512 3,
  .finish 0 2,
  .finish 1 1,
  .finish 1 3,
  .finish 0 0,
  .free 1 3033952 512,
  .alloc 4657728 512,
  .borrow 2 4657728 512 4,
  .finish 2 4,
  .free 2 4657728 512,
  .free 0 1558224 512]
theorem accepted5 : (exec empty trial5).isSome = true := by decide +kernel
#print axioms accepted5
-- tree-37.log
def trial6 : List Event := [.alloc 1558576 512,
  .alloc 3037056 512,
  .borrow 0 1558576 512 0,
  .borrow 1 3037056 512 1,
  .borrow 0 1558576 512 2,
  .borrow 1 3037056 512 3,
  .finish 1 1,
  .finish 0 0,
  .finish 0 2,
  .finish 1 3,
  .free 1 3037056 512,
  .alloc 3037056 512,
  .borrow 2 3037056 512 4,
  .finish 2 4,
  .free 2 3037056 512,
  .free 0 1558576 512]
theorem accepted6 : (exec empty trial6).isSome = true := by decide +kernel
#print axioms accepted6
