"
Miss profiling of closed PICs (Cogit>>notePICMiss:tag:method:sendSite:), a profiling tier for PICs:

- PICs fill without counting (newest case first), so a stable PIC costs nothing extra.
- A full PIC counts its misses, per missed class. Rare misses change nothing.
- When it reaches picMissThreshold misses it is profiled: its cases count their hits (through the
  counting stubs) during the next picMissThreshold misses.
- Then the most missed class replaces the least hit case if it was missed more often than that case
  was hit, the cases are ordered by count (most hit first; with the send site known, the most hit
  case takes case 1), and the PIC stops counting until its misses are frequent again.

Here PICs hold at most 3 cases (picMaxCases) and picMissThreshold is 4. Classes 0..2 are the cases of
the full PIC (self fullPIC); classes 3..5 miss it.
"
Class {
	#name : 'VMPICMissProfilingTest',
	#superclass : 'VMPICCaseOrderingTest',
	#instVars : [
		'missTable'
	],
	#pools : [
		'CogMethodConstants'
	],
	#category : 'VMMakerTests-JitTests',
	#package : 'VMMakerTests',
	#tag : 'JitTests'
}

{ #category : 'testing' }
VMPICMissProfilingTest class >> shouldInheritSelectors [

	^ false
]

{ #category : 'helpers' }
VMPICMissProfilingTest >> fullPIC [
	"A PIC with classes 0, 1 and 2: full (picMaxCases = 3), not counting"

	| pic |
	pic := self newPIC.
	self extend: pic withCase: 2.
	^ pic
]

{ #category : 'helpers' }
VMPICMissProfilingTest >> miss: pic with: k times: n [

	self miss: pic with: k times: n sendSite: 0
]

{ #category : 'helpers' }
VMPICMissProfilingTest >> miss: pic with: k times: n sendSite: aSendSite [
	"As cePICMiss:receiver: does when receiver k misses the full PIC"

	n timesRepeat: [
		cogit
			notePICMiss: pic
			tag: (picTypeTags at: k)
			method: (compiledMethods at: k)
			sendSite: aSendSite ]
]

{ #category : 'running' }
VMPICMissProfilingTest >> setUp [

	super setUp.
	missTable := self newOldSpaceObjectWithSlots: 8 * cogit picMissEntryWords.
	cogit initializePICMissTableAt: missTable + memory baseHeaderSize entries: 8.
	cogit instVarNamed: #picMissProfiling put: true.
	cogit instVarNamed: #picMissThreshold put: 4.
	cogit instVarNamed: #picMaxCases put: 3
]

{ #category : 'helpers' }
VMPICMissProfilingTest >> tags: indexes [

	^ indexes collect: [ :k | picTypeTags at: k ]
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testCompactionForgetsMissProfiles [

	| pic |
	pic := self fullPIC.
	self miss: pic with: 3 times: 3.
	self stopCounting. "as before a compaction"
	self miss: pic with: 3 times: 3.
	self deny: (cogit picIsCounting: pic)
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testFillingDoesNotCount [

	| pic |
	pic := self fullPIC.
	self assert: pic picNumCases equals: 3.
	self deny: (cogit picIsCounting: pic).
	self assert: (self tagsInCheckOrder: pic) asArray equals: (self tags: #( 2 1 ))
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testFrequentMissesStartProfiling [

	| pic |
	pic := self fullPIC.
	self miss: pic with: 3 times: 4.
	self assert: (cogit picIsCounting: pic).
	self assert: pic picNumCases equals: 3.
	self assert: (self tagsInCheckOrder: pic) asArray equals: (self tags: #( 2 1 )).
	0 to: 2 do: [ :k | self hit: pic case: k times: 1 ]
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testMostMissedClassCanTakeCase1 [
	"With the send site known, the most missed class can become the class at the send site"

	| pic |
	pic := self fullPIC.
	self linkSendSiteTo: pic.
	self miss: pic with: 3 times: 4 sendSite: sendSite.
	self send: 1 times: 2.
	self send: 2 times: 1.
	self send: 0 times: 1.
	self miss: pic with: 3 times: 4 sendSite: sendSite.
	self deny: (cogit picIsCounting: pic).
	self assert: self sendSiteTag equals: (picTypeTags at: 3).
	self send: 3 times: 1.
	self send: 1 times: 1.
	self send: 0 times: 1
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testMostMissedClassReplacesLeastHitCase [

	| pic |
	pic := self fullPIC.
	self miss: pic with: 3 times: 4.
	self hit: pic case: 1 times: 5.
	self hit: pic case: 2 times: 1.
	self hit: pic case: 0 times: 2.
	self miss: pic with: 3 times: 4.

	self deny: (cogit picIsCounting: pic).
	self assert: pic picNumCases equals: 3.
	"Ordered by count: class 1 (5 hits), then class 3 (4 misses); class 2 (1 hit) is gone"
	self assert: (self tagsInCheckOrder: pic) asArray equals: (self tags: #( 1 3 )).
	self hit: pic case: 3 times: 1.
	self hit: pic case: 1 times: 1.
	self hit: pic case: 0 times: 1
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testProfilingStartsAgainWhenMissesAreFrequentAgain [

	| pic |
	pic := self fullPIC.
	self miss: pic with: 3 times: 4.
	self hit: pic case: 1 times: 5.
	self miss: pic with: 3 times: 4.
	self deny: (cogit picIsCounting: pic).
	"Stable again: rare misses change nothing, frequent ones profile it again"
	self miss: pic with: 5 times: 3.
	self deny: (cogit picIsCounting: pic).
	self miss: pic with: 5 times: 1.
	self assert: (cogit picIsCounting: pic)
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testRareMissesLeaveThePICAlone [

	| pic |
	pic := self fullPIC.
	self miss: pic with: 3 times: 3.
	self deny: (cogit picIsCounting: pic).
	self assert: (self tagsInCheckOrder: pic) asArray equals: (self tags: #( 2 1 ))
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testReplacementTakesTheMostMissedClass [

	| pic |
	pic := self fullPIC.
	self miss: pic with: 3 times: 4.
	self hit: pic case: 1 times: 6.
	self hit: pic case: 2 times: 1.
	self miss: pic with: 4 times: 1.
	self miss: pic with: 3 times: 3. "4 misses now; class 3 is the most missed"

	self deny: (cogit picIsCounting: pic).
	self assert: (self tagsInCheckOrder: pic) asArray equals: (self tags: #( 1 3 ))
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testSeldomMissedClassOnlyReordersTheCases [
	"The missed class was missed less often than every case was hit: no replacement, the cases are
	 only ordered by count"

	| pic |
	pic := self fullPIC.
	self miss: pic with: 3 times: 4.
	self hit: pic case: 1 times: 6.
	self hit: pic case: 2 times: 5.
	self miss: pic with: 3 times: 4.

	self deny: (cogit picIsCounting: pic).
	self assert: (self tagsInCheckOrder: pic) asArray equals: (self tags: #( 1 2 ))
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testGivingUpIsOffByDefault [
	"Without picMissGiveUpCycles a PIC whose misses dominate is profiled again and again, never given up"

	| pic answers |
	pic := self fullPIC.
	answers := OrderedCollection new.
	20 timesRepeat: [
		3 to: 5 do: [ :k |
			answers add: (cogit notePICMiss: pic tag: (picTypeTags at: k) method: (compiledMethods at: k) sendSite: 0) ] ].
	self deny: (answers includes: 1)
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testPICGivesUpAfterBadWindows [
	"Misses only (the cases are not hit while profiling): every window is bad, the PIC gives up after 2"

	| pic answers profile |
	cogit instVarNamed: #picMissGiveUpCycles put: 2.
	pic := self fullPIC.
	answers := OrderedCollection new.
	20 timesRepeat: [
		3 to: 5 do: [ :k |
			answers add: (cogit notePICMiss: pic tag: (picTypeTags at: k) method: (compiledMethods at: k) sendSite: 0) ] ].
	self assert: (answers includes: 1).
	profile := cogit picMissEntryFor: pic create: false.
	self assert: (cogit picMissEntry: profile at: 6) equals: 2.
	self assert: (cogit picMissEntry: profile at: 2) equals: 2.
	self deny: (cogit picIsCounting: pic).
	"once given up, every miss answers 1"
	self assert: (answers copyFrom: (answers indexOf: 1) to: answers size) asSet asArray equals: #( 1 )
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testPICWhoseCasesAreHitDoesNotGiveUp [
	"In each profiling window the cases take more than 90% of the sends: the windows are good, the PIC
	 never gives up"

	| pic |
	cogit instVarNamed: #picMissGiveUpCycles put: 1.
	pic := self fullPIC.
	3 timesRepeat: [
		self miss: pic with: 3 times: 4. "frequent misses: the window starts"
		self assert: (cogit picIsCounting: pic).
		self hit: pic case: 1 times: 40.
		self miss: pic with: 3 times: 4 "the window ends: decision" ].
	self deny: (cogit picIsCounting: pic).
	self assert: (cogit picMissEntry: (cogit picMissEntryFor: pic create: false) at: 6) equals: 0.
	self assert: (cogit picMissEntry: (cogit picMissEntryFor: pic create: false) at: 3) equals: 3
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testPhase1OnlyCountsMisses [
	"PHARO_PIC_MISS_PHASES = 1: frequent misses never start a counting window"

	| pic |
	cogit instVarNamed: #picMissPhases put: 1.
	pic := self fullPIC.
	self miss: pic with: 3 times: 20.
	self deny: (cogit picIsCounting: pic).
	self assert: (cogit picMissEntry: (cogit picMissEntryFor: pic create: false) at: 3) equals: 0.
	self assert: (cogit picMissEntry: (cogit picMissEntryFor: pic create: false) at: 5) equals: 20
]

{ #category : 'tests' }
VMPICMissProfilingTest >> testPhase2CountsButDoesNotReplace [
	"PHARO_PIC_MISS_PHASES = 2: the window runs, then the PIC stops counting with the same classes"

	| pic tagsBefore |
	cogit instVarNamed: #picMissPhases put: 2.
	pic := self fullPIC.
	tagsBefore := (2 to: pic picNumCases) collect: [ :n | cogit picCaseTagAt: n inPIC: pic ].
	self miss: pic with: 3 times: 4.
	self assert: (cogit picIsCounting: pic).
	self miss: pic with: 3 times: 4.
	self deny: (cogit picIsCounting: pic).
	self
		assert: ((2 to: pic picNumCases) collect: [ :n | cogit picCaseTagAt: n inPIC: pic ]) asSet
		equals: tagsBefore asSet.
	self assert: (cogit picMissEntry: (cogit picMissEntryFor: pic create: false) at: 4) equals: 0
]

{ #category : 'helpers - learning' }
VMPICMissProfilingTest >> enableRL [
	"The learner on, with 2 actions (keep, replace), no exploration and a clock the tests move"

	| t |
	t := self newOldSpaceObjectWithSlots: cogit picRLTableWords.
	cogit initializePICRLTableAt: t + memory baseHeaderSize.
	cogit instVarNamed: #picRLActions put: 2
]

{ #category : 'helpers - learning' }
VMPICMissProfilingTest >> rlMiss: pic with: k times: n every: microseconds [
	"n misses of class k, microseconds apart"

	n timesRepeat: [
		cogit instVarNamed: #picRLFakeClock put: (cogit instVarNamed: #picRLFakeClock) + microseconds.
		cogit
			notePICMiss: pic
			tag: (picTypeTags at: k)
			method: (compiledMethods at: k)
			sendSite: 0 ]
]

{ #category : 'helpers - learning' }
VMPICMissProfilingTest >> rlState [
	"The state of a PIC missed by one class only, with no recent compaction: 1 class (0), dominant (2)"

	^ 2
]

{ #category : 'tests - learning' }
VMPICMissProfilingTest >> testRLRewardsAnActionAfterWhichMissesSlowDown [

	| pic |
	self enableRL.
	pic := self fullPIC.
	self rlMiss: pic with: 3 times: 4 every: 10. "decision: untrained, so replace (the higher action)"
	self assert: (cogit picRLChosen: 1) equals: 1.
	self assert: (cogit picRLUpdatesOf: self rlState action: 1) equals: 0.
	self rlMiss: pic with: 3 times: 4 every: 1000. "the next misses take 100 times longer"
	self assert: (cogit picRLUpdatesOf: self rlState action: 1) equals: 1.
	self assert: (cogit picRLValueOf: self rlState action: 1) > 0
]

{ #category : 'tests - learning' }
VMPICMissProfilingTest >> testRLPenalizesAnActionAfterWhichMissesSpeedUp [

	| pic |
	self enableRL.
	pic := self fullPIC.
	self rlMiss: pic with: 3 times: 4 every: 1000.
	self rlMiss: pic with: 3 times: 4 every: 1. "the next misses come 1000 times faster"
	self assert: (cogit picRLUpdatesOf: self rlState action: 1) equals: 1.
	self assert: (cogit picRLValueOf: self rlState action: 1) < 0
]

{ #category : 'tests - learning' }
VMPICMissProfilingTest >> testRLChoosesTheActionOfHighestValue [

	| pic before |
	self enableRL.
	cogit picRLValueOf: self rlState action: 0 put: 500.
	pic := self fullPIC.
	before := self tagsInCheckOrder: pic.
	self rlMiss: pic with: 3 times: 4 every: 10.
	self assert: (cogit picRLChosen: 0) equals: 1.
	self assert: (cogit picRLChosen: 1) equals: 0.
	self assert: (self tagsInCheckOrder: pic) equals: before.
	self deny: (cogit picIsCounting: pic)
]

{ #category : 'tests - learning' }
VMPICMissProfilingTest >> testRLProfileActionStartsTheCountingWindow [

	| pic |
	self enableRL.
	cogit instVarNamed: #picRLActions put: 3.
	pic := self fullPIC.
	self rlMiss: pic with: 3 times: 4 every: 10. "untrained: profile (the highest action)"
	self assert: (cogit picRLChosen: 2) equals: 1.
	self assert: (cogit picIsCounting: pic)
]

{ #category : 'tests - learning' }
VMPICMissProfilingTest >> testRLCompactionSettlesOnlyVisibleImprovements [

	| pic |
	self enableRL.
	pic := self fullPIC.
	self rlMiss: pic with: 3 times: 4 every: 10.
	cogit instVarNamed: #picRLFakeClock put: (cogit instVarNamed: #picRLFakeClock) + 5.
	cogit resetPICMissTable. "too early to tell: dropped"
	self assert: (cogit picRLUpdatesOf: self rlState action: 1) equals: 0.
	pic := self fullPIC.
	self rlMiss: pic with: 3 times: 4 every: 10.
	cogit instVarNamed: #picRLFakeClock put: (cogit instVarNamed: #picRLFakeClock) + 100000.
	cogit resetPICMissTable. "no miss for a long time: counted"
	self assert: (cogit picRLUpdatesOf: self rlState action: 1) equals: 1.
	self assert: (cogit picRLValueOf: self rlState action: 1) > 0
]

{ #category : 'tests - learning' }
VMPICMissProfilingTest >> testRLStateUsesDistinctClassesDominanceAndCompactions [

	| pic profile now |
	self enableRL.
	pic := self fullPIC.
	self miss: pic with: 3 times: 1.
	self miss: pic with: 4 times: 1.
	self miss: pic with: 5 times: 1.
	profile := cogit picMissEntryFor: pic create: false.
	now := cogit instVarNamed: #picRLFakeClock.
	cogit instVarNamed: #picRLUseCompaction put: 1.
	"3 classes (1), none dominant (0), no compaction (0)"
	self assert: (cogit picRLStateOf: profile misses: 3 now: now) equals: 4.
	cogit instVarNamed: #picRLLastCompaction put: now.
	self assert: (cogit picRLStateOf: profile misses: 3 now: now + 10) equals: 5.
	cogit instVarNamed: #picRLUseCompaction put: 0.
	self assert: (cogit picRLStateOf: profile misses: 3 now: now + 10) equals: 4
]

{ #category : 'tests - learning' }
VMPICMissProfilingTest >> testRLPolicyChangesWithExperience [
	"A made-up program in which replacing makes the next misses come 8 times faster, and keeping leaves
	 their pace. Untrained, the learner replaces (the higher action); from the rewards (and 30% random
	 decisions) it learns that keeping is better, and then keeps."

	| pic gap replaced chosenBefore |
	self enableRL.
	cogit instVarNamed: #picRLEpsilon put: 30.
	cogit instVarNamed: #picRLSeed put: 7.
	pic := self fullPIC.
	gap := 80.
	self assert: (cogit picRLChoose: self rlState) equals: 1.
	60 timesRepeat: [
		chosenBefore := cogit picRLChosen: 1.
		self rlMiss: pic with: 3 times: 4 every: gap.
		replaced := (cogit picRLChosen: 1) > chosenBefore.
		gap := replaced ifTrue: [ 10 ] ifFalse: [ 80 ] ].
	self assert: (cogit picRLUpdatesOf: self rlState action: 0) > 0.
	self assert: (cogit picRLUpdatesOf: self rlState action: 1) > 0.
	self assert: (cogit picRLValueOf: self rlState action: 0) > (cogit picRLValueOf: self rlState action: 1).
	cogit instVarNamed: #picRLEpsilon put: 0.
	self assert: (cogit picRLChoose: self rlState) equals: 0
]
