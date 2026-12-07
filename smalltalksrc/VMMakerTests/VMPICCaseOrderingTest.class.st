"
Closed PICs that order their cases by hit count (Cogit>>rewriteCasesOfPIC:adding:tag:objRef:target:counting:).

While a PIC is not full, its cases to machine code methods jump through counting stubs that add one to a counter
(in the PIC counter pool) before jumping to the method. Each time a case is added, the cases are sorted by count,
most hit first. Case 1 is counted too; its class is at the send site, so the most hit case takes case 1 only when
the send site is known (cePICMiss:receiver:, see the tests with a linked send site). When the PIC is full it stops counting:
cases jump directly to their methods again.

All the tests of the superclass also run here, with counting on.
Receiver k (receivers at: k) has the class tag of case k (picTypeTags at: k).
"
Class {
	#name : 'VMPICCaseOrderingTest',
	#superclass : 'VMSimpleStackBasedCogitPolymorphicPICTest',
	#instVars : [
		'receivers',
		'counterPool',
		'sendSite'
	],
	#pools : [
		'CogMethodConstants'
	],
	#category : 'VMMakerTests-JitTests',
	#package : 'VMMakerTests',
	#tag : 'JitTests'
}

{ #category : 'testing' }
VMPICCaseOrderingTest class >> shouldInheritSelectors [
	"Also run the PIC tests of the superclass, with counting on"

	^ true
]

{ #category : 'helpers' }
VMPICCaseOrderingTest >> assertPIC: pic hits: hitMethod [
	"As in the superclass, except that a hit through a counting stub does not keep ClassReg
	 (the stub uses it for the counter address)"

	machineSimulator receiverRegisterValue: receiver.
	machineSimulator classRegisterValue: (picTypeTags at: 0).
	self
		runFrom: pic address + cogit entryOffset
		until: hitMethod address + cogit noCheckEntryOffset.
	self
		assert: machineSimulator instructionPointerRegisterValue
		equals: hitMethod address + cogit noCheckEntryOffset.
	self assert: machineSimulator receiverRegisterValue equals: receiver
]

{ #category : 'helpers' }
VMPICCaseOrderingTest >> countOfCaseWithTag: aTag in: pic [

	2 to: pic picNumCases do: [ :n |
		(cogit picCaseTagAt: n inPIC: pic) = aTag ifTrue: [
			^ cogit picCountOfCase: n inPIC: pic ] ].
	self fail: 'no case with this tag'
]

{ #category : 'helpers' }
VMPICCaseOrderingTest >> extend: pic withCase: k [

	cogit
		cogExtendPIC: pic
		CaseNMethod: (compiledMethods at: k)
		tag: (picTypeTags at: k)
		isMNUCase: false
]

{ #category : 'helpers' }
VMPICCaseOrderingTest >> hit: pic case: k times: n [
	"Send to receiver k through the PIC n times; each send must reach the method of case k"

	n timesRepeat: [
		machineSimulator receiverRegisterValue: (receivers at: k).
		machineSimulator classRegisterValue: (picTypeTags at: 0).
		self
			runFrom: pic address + cogit entryOffset
			until: (cogMethods at: k) address + cogit noCheckEntryOffset.
		self
			assert: machineSimulator instructionPointerRegisterValue
			equals: (cogMethods at: k) address + cogit noCheckEntryOffset ]
]

{ #category : 'helpers' }
VMPICCaseOrderingTest >> newPIC [
	"A PIC with case 0 (class at the send site) and case 1"

	^ cogit
		  cogPICSelector: selector
		  numArgs: numArgs
		  Case0Method: (cogMethods at: 0)
		  Case1Method: (compiledMethods at: 1)
		  tag: (picTypeTags at: 1)
		  isMNUCase: false
]

{ #category : 'running' }
VMPICCaseOrderingTest >> setUp [

	super setUp.
	"A pool of 4 counter blocks in the heap (writable by the simulated machine code)"
	counterPool := self newOldSpaceObjectWithSlots: 4 * 5.
	cogit
		initializePICCounterPoolAt: counterPool + memory baseHeaderSize
		blocks: 4.
	receivers := Dictionary new.
	0 to: 5 do: [ :k |
		receivers
			at: k
			put: (self
					 newOldSpaceObjectWithSlots: 0
					 classIndex: (picTypeTags at: k)) ]
]

{ #category : 'helpers' }
VMPICCaseOrderingTest >> stopCounting [
	"As a compaction does: stop all counting, then flush the instruction cache"

	cogit stopCountingInAllPICs.
	cogit
		flushICacheFrom: cogit methodZoneBase
		to: cogit methodZone freeStart
]

{ #category : 'helpers' }
VMPICCaseOrderingTest >> tagsInCheckOrder: pic [
	"The class tags of cases 2..N in the order the PIC checks them (after case 1)"

	^ (pic picNumCases to: 2 by: -1) collect: [ :n |
		  cogit picCaseTagAt: n inPIC: pic ]
]

{ #category : 'helpers' }
VMPICCaseOrderingTest >> targetOfCaseWithTag: aTag in: pic [

	2 to: pic picNumCases do: [ :n |
		(cogit picCaseTagAt: n inPIC: pic) = aTag ifTrue: [
			^ cogit picCaseTargetAt: n inPIC: pic ] ].
	self fail: 'no case with this tag'
]

{ #category : 'tests - counting' }
VMPICCaseOrderingTest >> testCountsAreKeptWhenReordering [

	| pic |
	pic := self newPIC.
	self extend: pic withCase: 2.
	self hit: pic case: 1 times: 1.
	self hit: pic case: 2 times: 4.

	self extend: pic withCase: 3.

	self assert: (self countOfCaseWithTag: (picTypeTags at: 2) in: pic) equals: 4.
	self assert: (self countOfCaseWithTag: (picTypeTags at: 1) in: pic) equals: 1.
	self assert: (self countOfCaseWithTag: (picTypeTags at: 3) in: pic) equals: 0
]

{ #category : 'tests - ordering' }
VMPICCaseOrderingTest >> testExtensionPutsMostHitCaseFirst [

	| pic |
	pic := self newPIC.
	self extend: pic withCase: 2.
	self hit: pic case: 1 times: 1.
	self hit: pic case: 2 times: 4.

	self extend: pic withCase: 3.

	self
		assert: (self tagsInCheckOrder: pic) asArray
		equals: { picTypeTags at: 2. picTypeTags at: 1. picTypeTags at: 3 }
]

{ #category : 'tests - full' }
VMPICCaseOrderingTest >> testFullPICJumpsDirectlyToMethods [

	| pic |
	pic := self newPIC.
	2 to: 5 do: [ :k | self extend: pic withCase: k ].

	self assert: pic picNumCases equals: 6. "MaxPICCases"
	self deny: (cogit picIsCounting: pic).
	1 to: 5 do: [ :k |
		self
			assert: (self targetOfCaseWithTag: (picTypeTags at: k) in: pic)
			equals: (cogMethods at: k) address + cogit noCheckEntryOffset ]
]

{ #category : 'tests - full' }
VMPICCaseOrderingTest >> testFullPICIsOrderedByCounts [

	| pic |
	pic := self newPIC.
	2 to: 4 do: [ :k | self extend: pic withCase: k ].
	self hit: pic case: 1 times: 1.
	self hit: pic case: 2 times: 2.
	self hit: pic case: 3 times: 5.
	self hit: pic case: 4 times: 3.

	"The last case fills the PIC: it has no hits and goes last"
	self extend: pic withCase: 5.

	self
		assert: (self tagsInCheckOrder: pic) asArray
		equals: ({ 3. 4. 2. 1. 5 } collect: [ :k | picTypeTags at: k ])
]

{ #category : 'tests - full' }
VMPICCaseOrderingTest >> testFullPICStillHitsEveryCase [

	| pic |
	pic := self newPIC.
	2 to: 4 do: [ :k | self extend: pic withCase: k ].
	self hit: pic case: 3 times: 2.
	self extend: pic withCase: 5.

	0 to: 5 do: [ :k | self hit: pic case: k times: 1 ]
]

{ #category : 'tests - counting' }
VMPICCaseOrderingTest >> testHitThroughStubReachesMethodAndCounts [

	| pic |
	pic := self newPIC.
	self extend: pic withCase: 2.

	self hit: pic case: 2 times: 3.
	self hit: pic case: 1 times: 2.

	self assert: (self countOfCaseWithTag: (picTypeTags at: 2) in: pic) equals: 3.
	self assert: (self countOfCaseWithTag: (picTypeTags at: 1) in: pic) equals: 2
]

{ #category : 'tests - counting' }
VMPICCaseOrderingTest >> testHitsOfCase1AreCounted [

	| pic |
	pic := self newPIC.
	self hit: pic case: 0 times: 3.

	self assert: (cogit picCountOfCase: 1 inPIC: pic) equals: 3.
	self assert: (self countOfCaseWithTag: (picTypeTags at: 1) in: pic) equals: 0
]

{ #category : 'tests - counting' }
VMPICCaseOrderingTest >> testNewPICCountsItsSecondCase [

	| pic |
	pic := self newPIC.

	self assert: (cogit picIsCounting: pic).
	self
		assert: (cogit picTargetOf: (cogit picCaseTargetAt: 2 inPIC: pic) inPIC: pic)
		equals: (cogMethods at: 1) address + cogit noCheckEntryOffset
]

{ #category : 'tests - no pool' }
VMPICCaseOrderingTest >> testWithoutPoolNewestCaseIsCheckedFirst [

	| pic |
	cogit initializePICCounterPoolAt: 0 blocks: 0.
	pic := self newPIC.
	self extend: pic withCase: 2.

	self deny: (cogit picIsCounting: pic).
	self
		assert: (self tagsInCheckOrder: pic) asArray
		equals: { picTypeTags at: 2. picTypeTags at: 1 }
]

{ #category : 'tests - no pool' }
VMPICCaseOrderingTest >> testPoolExhaustedPICDoesNotCountButWorks [

	| first second |
	cogit initializePICCounterPoolAt: counterPool + memory baseHeaderSize blocks: 1.
	first := self newPIC.
	second := self newPIC.
	self extend: second withCase: 2.

	self assert: (cogit picIsCounting: first).
	self deny: (cogit picIsCounting: second).
	1 to: 2 do: [ :k | self hit: second case: k times: 1 ]
]

{ #category : 'tests - stop' }
VMPICCaseOrderingTest >> testStopCountingOrdersAndJumpsDirectly [

	| pic |
	pic := self newPIC.
	self extend: pic withCase: 2.
	self extend: pic withCase: 3.
	self hit: pic case: 3 times: 1.
	self hit: pic case: 1 times: 3.

	self stopCounting.

	self deny: (cogit picIsCounting: pic).
	self
		assert: (self tagsInCheckOrder: pic) asArray
		equals: ({ 1. 3. 2 } collect: [ :k | picTypeTags at: k ]).
	1 to: 3 do: [ :k | self hit: pic case: k times: 1 ]
]

{ #category : 'tests - stop' }
VMPICCaseOrderingTest >> testStopCountingThenExtendCountsAgain [

	| pic |
	pic := self newPIC.
	self extend: pic withCase: 2.
	self stopCounting.

	self extend: pic withCase: 3.

	self assert: (cogit picIsCounting: pic).
	1 to: 3 do: [ :k | self hit: pic case: k times: 1 ]
]

{ #category : 'helpers' }
VMPICCaseOrderingTest >> tagsVisitedOnMissIn: pic [
	"Single-step a send that misses every case and answer the class tags of cases 2..N in the
	 order the machine code reaches them (the real check order, not the layout)"

	| caseSize starts visited missReceiver pc steps |
	caseSize := cogit instVarNamed: #picCaseSize.
	starts := Dictionary new.
	2 to: pic picNumCases do: [ :n |
		starts
			at: (cogit addressOfEndOfCase: n inPIC: pic) - caseSize
			put: (cogit picCaseTagAt: n inPIC: pic) ].
	visited := OrderedCollection new.
	missReceiver := self newOldSpaceObjectWithSlots: 0 classIndex: receiverTag + 20.
	machineSimulator receiverRegisterValue: missReceiver.
	machineSimulator classRegisterValue: (picTypeTags at: 0).
	pc := pic address + cogit entryOffset.
	steps := 0.
	[ pc ~= cogit cePICMissTrampoline and: [ (steps := steps + 1) < 1000 ] ] whileTrue: [
		starts at: pc ifPresent: [ :tag | visited add: tag ].
		machineSimulator startAt: pc until: 0 timeout: 0 count: 1.
		pc := machineSimulator instructionPointerRegisterValue ].
	self assert: pc equals: cogit cePICMissTrampoline.
	^ visited asArray
]

{ #category : 'tests - ordering' }
VMPICCaseOrderingTest >> testMachineCodeChecksMostHitCaseFirst [

	| pic |
	pic := self newPIC.
	self extend: pic withCase: 2.
	self hit: pic case: 1 times: 1.
	self hit: pic case: 2 times: 4.

	self extend: pic withCase: 3.

	self
		assert: (self tagsVisitedOnMissIn: pic)
		equals: { picTypeTags at: 2. picTypeTags at: 1. picTypeTags at: 3 }
]

{ #category : 'tests - ordering' }
VMPICCaseOrderingTest >> testMachineCodeChecksFullPICByCounts [

	| pic |
	pic := self newPIC.
	2 to: 4 do: [ :k | self extend: pic withCase: k ].
	self hit: pic case: 1 times: 1.
	self hit: pic case: 2 times: 2.
	self hit: pic case: 3 times: 5.
	self hit: pic case: 4 times: 3.

	self extend: pic withCase: 5.

	self
		assert: (self tagsVisitedOnMissIn: pic)
		equals: ({ 3. 4. 2. 1. 5 } collect: [ :k | picTypeTags at: k ])
]

{ #category : 'tests - ordering' }
VMPICCaseOrderingTest >> testTiesKeepTheOrderTheCasesWereAdded [

	| pic |
	pic := self newPIC.
	2 to: 4 do: [ :k | self extend: pic withCase: k ].

	self
		assert: (self tagsInCheckOrder: pic) asArray
		equals: ({ 1. 2. 3. 4 } collect: [ :k | picTypeTags at: k ])
]

{ #category : 'tests - stubs' }
VMPICCaseOrderingTest >> testFreedTargetIsFoundThroughStub [

	| pic |
	pic := self newPIC.
	self extend: pic withCase: 2.
	self assert: (cogit picIsCounting: pic).

	"picHasFreedTargets: checks the target types; the test methods have none"
	0 to: 2 do: [ :k | (cogMethods at: k) cmType: CMMethod ].
	self assert: (cogit picI: pic hasTarget: (cogMethods at: 2)).
	self deny: (cogit picHasFreedTargets: pic).
	(cogMethods at: 2) cmType: CMFree.
	self assert: (cogit picHasFreedTargets: pic)
]

{ #category : 'helpers - send site' }
VMPICCaseOrderingTest >> extend: pic withCaseFromSendSite: k [
	"As cePICMiss:receiver: does: the send site linked to pic is known"

	cogit
		cogExtendPIC: pic
		CaseNMethod: (compiledMethods at: k)
		tag: (picTypeTags at: k)
		isMNUCase: false
		sendSite: sendSite
]

{ #category : 'helpers - send site' }
VMPICCaseOrderingTest >> linkSendSiteTo: pic [
	"Compile a send of selector, link it to pic with the class tag of case 0 (as ceSICMiss: does)
	 and remember the return address of the send in sendSite"

	| sendingMethod |
	sendTrampolineAddress := self compile: [ cogit RetN: 0 ].
	cogit ordinarySendTrampolineAt: 0 put: sendTrampolineAddress.
	self createFramefulCallFrom: callerAddress.
	cogit byte0: 0.
	sendingMethod := methodBuilder
		                 newMethod;
		                 literals: { selector };
		                 buildMethod.
	cogit methodObj: sendingMethod.
	sendAddress := self compile: [ cogit genSendLiteralSelector0ArgsBytecode ].
	self pushAddress: (receivers at: 0).
	self runFrom: sendAddress until: sendTrampolineAddress.
	sendSite := machineSimulator getReturnAddress.
	cogit
		linkSendAt: sendSite
		in: sendingMethod
		to: pic
		offset: cogit entryOffset
		receiver: (receivers at: 0).
	self assert: self sendSiteTag equals: (picTypeTags at: 0)
]

{ #category : 'helpers - send site' }
VMPICCaseOrderingTest >> send: k times: n [
	"Run the linked send with receiver k n times; each send must reach the method of case k"

	n timesRepeat: [
		self createFramefulCallFrom: callerAddress.
		self pushAddress: (receivers at: k).
		self
			runFrom: sendAddress
			until: (cogMethods at: k) address + cogit noCheckEntryOffset.
		self
			assert: machineSimulator instructionPointerRegisterValue
			equals: (cogMethods at: k) address + cogit noCheckEntryOffset ]
]

{ #category : 'helpers - send site' }
VMPICCaseOrderingTest >> sendSiteTag [

	^ cogit backend inlineCacheTagAt: sendSite
]

{ #category : 'helpers - send site' }
VMPICCaseOrderingTest >> targetOfCase1In: pic [

	^ cogit picTargetOf: (cogit picCaseTargetAt: 1 inPIC: pic) inPIC: pic
]

{ #category : 'tests - case 1' }
VMPICCaseOrderingTest >> testLinkedSendReachesEveryCase [

	| pic |
	pic := self newPIC.
	self linkSendSiteTo: pic.
	self extend: pic withCaseFromSendSite: 2.

	0 to: 2 do: [ :k | self send: k times: 1 ]
]

{ #category : 'tests - case 1' }
VMPICCaseOrderingTest >> testMostHitCaseTakesCase1 [

	| pic |
	pic := self newPIC.
	self linkSendSiteTo: pic.
	self extend: pic withCaseFromSendSite: 2.
	self send: 0 times: 1.
	self send: 2 times: 3.

	self extend: pic withCaseFromSendSite: 3.

	self assert: self sendSiteTag equals: (picTypeTags at: 2).
	self
		assert: (self targetOfCase1In: pic)
		equals: (cogMethods at: 2) address + cogit noCheckEntryOffset.
	self assert: (cogit picCountOfCase: 1 inPIC: pic) equals: 3.
	"The old case 1 (1 hit) is sorted with the others"
	self
		assert: (self tagsInCheckOrder: pic) asArray
		equals: ({ 0. 1. 3 } collect: [ :k | picTypeTags at: k ]).
	self assert: (self countOfCaseWithTag: (picTypeTags at: 0) in: pic) equals: 1.
	0 to: 3 do: [ :k | self send: k times: 1 ]
]

{ #category : 'tests - case 1' }
VMPICCaseOrderingTest >> testCase1StaysWhenItIsHitMost [

	| pic |
	pic := self newPIC.
	self linkSendSiteTo: pic.
	self extend: pic withCaseFromSendSite: 2.
	self send: 0 times: 4.
	self send: 2 times: 3.

	self extend: pic withCaseFromSendSite: 3.

	self assert: self sendSiteTag equals: (picTypeTags at: 0).
	self
		assert: (self targetOfCase1In: pic)
		equals: (cogMethods at: 0) address + cogit noCheckEntryOffset.
	self
		assert: (self tagsInCheckOrder: pic) asArray
		equals: ({ 2. 1. 3 } collect: [ :k | picTypeTags at: k ])
]

{ #category : 'tests - case 1' }
VMPICCaseOrderingTest >> testTieWithCase1KeepsCase1 [

	| pic |
	pic := self newPIC.
	self linkSendSiteTo: pic.
	self extend: pic withCaseFromSendSite: 2.
	self send: 0 times: 2.
	self send: 2 times: 2.

	self extend: pic withCaseFromSendSite: 3.

	self assert: self sendSiteTag equals: (picTypeTags at: 0)
]

{ #category : 'tests - case 1' }
VMPICCaseOrderingTest >> testWithoutSendSiteCase1Stays [

	| pic |
	pic := self newPIC.
	self extend: pic withCase: 2.
	self hit: pic case: 2 times: 5.

	self extend: pic withCase: 3.

	self
		assert: (self targetOfCase1In: pic)
		equals: (cogMethods at: 0) address + cogit noCheckEntryOffset.
	self assert: (self tagsInCheckOrder: pic) first equals: (picTypeTags at: 2)
]

{ #category : 'tests - case 1' }
VMPICCaseOrderingTest >> testFullPICPromotesMostHitCaseAndStopsCounting [
	"The example of the xray: the type added after the first one and hit most is checked first"

	| pic |
	pic := self newPIC.
	self linkSendSiteTo: pic.
	2 to: 4 do: [ :k | self extend: pic withCaseFromSendSite: k ].
	self send: 0 times: 1.
	self send: 1 times: 2.
	self send: 3 times: 5.

	self extend: pic withCaseFromSendSite: 5.

	self deny: (cogit picIsCounting: pic).
	self assert: self sendSiteTag equals: (picTypeTags at: 3).
	self
		assert: (self targetOfCase1In: pic)
		equals: (cogMethods at: 3) address + cogit noCheckEntryOffset.
	self
		assert: (self tagsInCheckOrder: pic) asArray
		equals: ({ 1. 0. 2. 4. 5 } collect: [ :k | picTypeTags at: k ]).
	0 to: 5 do: [ :k | self send: k times: 1 ]
]

{ #category : 'tests - case 1' }
VMPICCaseOrderingTest >> testMachineCodeChecksPromotedCaseFirst [

	| pic |
	pic := self newPIC.
	self linkSendSiteTo: pic.
	self extend: pic withCaseFromSendSite: 2.
	self send: 2 times: 3.
	self extend: pic withCaseFromSendSite: 3.

	"Sending receiver 2 does not go through any case after case 1"
	self createFramefulCallFrom: callerAddress.
	self pushAddress: (receivers at: 2).
	self
		runFrom: sendAddress
		until: (cogMethods at: 2) address + cogit noCheckEntryOffset.
	self
		assert: machineSimulator instructionPointerRegisterValue
		equals: (cogMethods at: 2) address + cogit noCheckEntryOffset.
	self assert: (cogit picCountOfCase: 1 inPIC: pic) equals: 4
]

{ #category : 'tests - max cases' }
VMPICCaseOrderingTest >> testByDefaultPICHoldsMaxPICCases [

	| pic max |
	max := Cogit classVarNamed: #MaxPICCases.
	self assert: cogit picMaxCases equals: max.
	self assert: cogit picMaxCasesFromEnvironment equals: max.
	pic := self newPIC.
	2 to: max - 1 do: [ :k |
		self deny: (cogit picIsFull: pic).
		self extend: pic withCase: k ].
	self assert: pic picNumCases equals: max.
	self assert: (cogit picIsFull: pic)
]

{ #category : 'tests - max cases' }
VMPICCaseOrderingTest >> testPICWithMaxCasesIsFullAtThatSize [

	| pic |
	cogit instVarNamed: #picMaxCases put: 3.
	pic := self newPIC.
	self deny: (cogit picIsFull: pic).
	self extend: pic withCase: 2.
	self assert: pic picNumCases equals: 3.
	self assert: (cogit picIsFull: pic)
]

{ #category : 'tests - max cases' }
VMPICCaseOrderingTest >> testPICWithMaxCasesStopsCountingAtThatSize [
	"Counting stops when the PIC reaches picMaxCases (as at MaxPICCases by default): its cases
	 jump directly to their methods"

	| pic |
	cogit instVarNamed: #picMaxCases put: 3.
	pic := self newPIC.
	self assert: (cogit picIsCounting: pic).
	self extend: pic withCase: 2.
	self deny: (cogit picIsCounting: pic).
	0 to: 2 do: [ :k | self hit: pic case: k times: 1 ]
]

{ #category : 'tests - max cases' }
VMPICCaseOrderingTest >> testPICWithMaxCasesTwoIsFullWhenCreated [

	| pic |
	cogit instVarNamed: #picMaxCases put: 2.
	pic := self newPIC.
	self assert: pic picNumCases equals: 2.
	self assert: (cogit picIsFull: pic).
	self deny: (cogit picIsCounting: pic).
	0 to: 1 do: [ :k | self hit: pic case: k times: 1 ]
]
