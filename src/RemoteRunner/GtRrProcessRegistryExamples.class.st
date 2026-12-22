"
Examples of {{gtClass:GtRrProcessRegistry}}: weak retention, registration before a forked process runs, idempotent registration, and terminating all, including work forked by an unwind block during termination, while leaving the calling process alone.
Every example uses a fresh registry, never the unique instance, so that it only terminates its own processes.
"
Class {
	#name : #GtRrProcessRegistryExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#category : #'RemoteRunner-Examples'
}

{ #category : #examples }
GtRrProcessRegistryExamples >> blockingUnwindIsReportedAsSurvivor [
	"A process whose unwind block never ends doesn't block terminating all: it is given up after the termination timeout and reported as a survivor, with the helper still terminating it.
	The unwind block waits on a semaphore that only the clean-up signals"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore blocker process start elapsed report |
	registry := self newRegistry.
	registry terminationTimeout: 200 milliSeconds.
	semaphore := Semaphore new.
	blocker := Semaphore new.
	process := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples blocking unwind'
				do: [[semaphore wait] ensure: [blocker wait]].
	
	[start := Time millisecondClockValue.
	report := registry terminateAll.
	elapsed := Time millisecondsSince: start.
	self assert: elapsed < 2000.
	self assert: process isTerminated not.
	self assert: report survivors asArray equals: {process}.
	self assert: report terminatedProcesses isEmpty.
	self assert: report timeouts size equals: 1.
	self assert: report timeouts first key identicalTo: process.
	self assert: report timeouts first value isTerminated not]
			ensure: 
				[blocker signal.
				self waitFor: 
						[process isTerminated and: 
								[report isNil
									or: [report timeouts allSatisfy: [:each | each value isTerminated]]]]
					description: 'The blocked process or its helper did not end after the clean-up'].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> callingProcessIsNotSuspended [
	"Suspending all leaves the calling process alone, even when it is registered, while it suspends the other processes"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore other report |
	registry := self newRegistry.
	semaphore := Semaphore new.
	registry registerProcess: Processor activeProcess.
	other := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples other'
				do: [semaphore wait].
	
	[report := registry suspendAll.
	self assert: Processor activeProcess isSuspended not.
	self assert: other isSuspended.
	self assert: report suspendedProcesses asArray equals: {other}]
			ensure: [other terminate].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> callingProcessIsNotTerminated [
	"Terminating all leaves the calling process alone, even when it is registered, while it terminates the other processes"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore other report |
	registry := self newRegistry.
	semaphore := Semaphore new.
	registry registerProcess: Processor activeProcess.
	other := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples other'
				do: [semaphore wait].
	
	[report := registry terminateAll.
	self assert: (registry processes includes: Processor activeProcess).
	self assert: other isTerminated.
	self assert: report terminatedProcesses asArray equals: {other}.
	self assert: report survivors isEmpty]
			ensure: [other terminate].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> errorOnOneEntryDoesNotStopTheOthers [
	"An error signalled while cancelling one entry is reported, and terminating all carries on with the others: here a promise whose #cancelHard fails, next to a waiting process"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore failing process report |
	registry := self newRegistry.
	semaphore := Semaphore new.
	failing := registry registerPromise: GtRrProcessRegistryFailingPromise new.
	process := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples waiting'
				do: [semaphore wait].
	
	[report := registry terminateAll.
	self assert: process isTerminated.
	self assert: report rounds equals: 1.
	self assert: report terminatedProcesses asArray equals: {process}.
	self assert: report cancelledPromises isEmpty.
	self assert: report errors size equals: 1.
	self assert: report errors first key identicalTo: failing.
	self assert: report errors first value messageText
		equals: 'Cancelling fails on purpose'.
	self assert: report survivors asArray equals: {failing}]
			ensure: [process terminate].
	^report
]

{ #category : #accessing }
GtRrProcessRegistryExamples >> isInsideRegistration: aProcess [
	| context |
	context := aProcess suspendedContext.
	[context isNil] whileFalse: 
			[(context isBlockContext
				and: [context homeMethod == (GtRrProcessRegistry >> #registerProcess:)])
					ifTrue: [^true].
			context := context sender].
	^false
]

{ #category : #accessing }
GtRrProcessRegistryExamples >> newRegistry [
	"Answer a fresh registry, never the unique instance, so that #terminateAll only touches the processes and promises of the example"
	^GtRrProcessRegistry new
]

{ #category : #examples }
GtRrProcessRegistryExamples >> processIsRegisteredBeforeItRuns [
	"A process forked by the registry is registered before it is resumed: here it runs at a higher priority, so at once, and already finds itself in the registry"
	<gtExample>
	<return: #GtRrProcessRegistry>
	| registry process foundItself |
	registry := self newRegistry.
	foundItself := false.
	process := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples looking for itself'
				do: [foundItself := registry processes includes: Processor activeProcess].
	
	[self assert: process isTerminated.
	self assert: foundItself.
	self assert: process name
		equals: 'GtRrProcessRegistryExamples looking for itself']
			ensure: [process terminate].
	^registry
]

{ #category : #examples }
GtRrProcessRegistryExamples >> registeredBeforeDelayInStartupList [
	"The registry suspends its processes at image resume before Delay is started, see GtRrProcessRegistry class>>#startUp:. It is in the system category, as Delay is"
	<gtExample>
	<return: #Array>
	| handledIds systemIds registryIndex delayIndex |
	handledIds := SessionManager default startupList
				collect: [:each | each handledId].
	registryIndex := handledIds indexOf: #GtRrProcessRegistry.
	delayIndex := handledIds indexOf: #Delay.
	self assert: registryIndex > 0.
	self assert: delayIndex > 0.
	self assert: registryIndex < delayIndex.
	systemIds := SessionManager default systemCategory prioritizedList
				collect: [:each | each handledId].
	self assert: (systemIds indexOf: #GtRrProcessRegistry) > 0.
	self assert: (systemIds indexOf: #GtRrProcessRegistry)
				< (systemIds indexOf: #Delay).
	^handledIds
]

{ #category : #examples }
GtRrProcessRegistryExamples >> registeringTwiceKeepsOneEntry [
	"Registering a process or a promise answers it; registering it again keeps a single entry"
	<gtExample>
	<return: #GtRrProcessRegistry>
	| registry process promise |
	registry := self newRegistry.
	process := [] newProcess.
	promise := [42] asAsyncFuture await.
	
	[self assert: (registry registerProcess: process) identicalTo: process.
	self assert: (registry registerProcess: process) identicalTo: process.
	self assert: registry processes size equals: 1.
	self assert: (registry registerPromise: promise) identicalTo: promise.
	self assert: (registry registerPromise: promise) identicalTo: promise.
	self assert: registry promises size equals: 1]
			ensure: [process terminate].
	^registry
]

{ #category : #examples }
GtRrProcessRegistryExamples >> registryMutexHeldBySuspendedProcessIsReleased [
	"A registered process suspended inside #registerProcess:, so while it holds the registry's mutex, doesn't block #terminateSuspended, which terminates it and so releases the mutex.
	The process is stepped into the registration, see #stepIntoRegistration:, and a registration from another process waits for the mutex meanwhile"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry stepped blocked blockedDone finished phaseTwo report |
	registry := self newRegistry.
	stepped := [registry registerProcess: self terminatedProcess] newProcess.
	stepped name: 'GtRrProcessRegistryExamples inside registration'.
	registry registerProcess: stepped.
	blockedDone := Semaphore new.
	finished := Semaphore new.
	
	[self stepIntoRegistration: stepped.
	blocked := 
			[registry registerProcess: self terminatedProcess.
			blockedDone signal]
					forkAt: Processor activePriority + 1
					named: 'GtRrProcessRegistryExamples blocked registration'.
	self assert: (blockedDone waitTimeoutMilliseconds: 100)
		description: 'The registry mutex is not held by the stepped process'.
	registry suspendAll.
	phaseTwo := 
			[report := registry terminateSuspended.
			finished signal]
					forkAt: Processor activePriority
					named: 'GtRrProcessRegistryExamples phase 2'.
	self deny: (finished waitTimeoutSeconds: 5)
		description: 'terminateSuspended did not complete'.
	self assert: stepped isTerminated.
	self deny: (blockedDone waitTimeoutMilliseconds: 1000)
		description: 'The registry mutex was not released'.
	self assert: report terminatedProcesses asArray equals: {stepped}]
			ensure: 
				[phaseTwo ifNotNil: [phaseTwo terminate].
				stepped terminate.
				blocked ifNotNil: [blocked terminate]].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> snapshotCallerIsNotSuspended [
	"The process that saves the image waits in SessionManager>>#snapshot:andQuit: while another process takes the snapshot. When the image resumes, it runs the deferred startup actions, e.g. the command line handler that starts a worker: suspending all leaves it alone, even when it is registered, while it suspends the other processes"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry manager semaphore caller other report |
	registry := self newRegistry.
	manager := GtRrProcessRegistrySnapshotSessionManager new.
	semaphore := Semaphore new.
	caller := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples snapshot caller'
				do: [manager snapshot: true andQuit: false].
	other := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples other'
				do: [semaphore wait].
	
	[self deny: (manager snapshotStarted waitTimeoutMilliseconds: 1000)
		description: 'The snapshot did not start'.
	self assert: caller isWaiting.
	report := registry suspendAll.
	self assert: caller isSuspended not.
	self assert: other isSuspended.
	self assert: report suspendedProcesses asArray equals: {other}]
			ensure: 
				[caller terminate.
				other terminate.
				manager terminateSnapshot].
	^report
]

{ #category : #accessing }
GtRrProcessRegistryExamples >> stepIntoRegistration: aProcess [
	"Step aProcess, a new process that registers a process, until it is inside the critical block of GtRrProcessRegistry>>#registerProcess:, so that it owns the registry's mutex. It stays suspended there"
	| steps |
	steps := 0.
	[self isInsideRegistration: aProcess] whileFalse: 
			[steps := steps + 1.
			self assert: steps < 10000
				description: 'The process did not get into the registration'.
			aProcess step]
]

{ #category : #examples }
GtRrProcessRegistryExamples >> suspendAllSuspendsWithoutUnwinding [
	"Suspending all, phase 1 at image resume, suspends a waiting process without terminating it: its unwind block hasn't run. A pending promise is recorded but not cancelled, and both are kept in the suspension report"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore unwound process promise report |
	registry := self newRegistry.
	semaphore := Semaphore new.
	unwound := false.
	process := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples waiting'
				do: [[semaphore wait] ensure: [unwound := true]].
	promise := registry registerPromise: [semaphore wait] asAsyncFuture await.
	
	[self assert: process isWaiting.
	report := registry suspendAll.
	self assert: process isSuspended.
	self assert: process isTerminated not.
	self assert: unwound not.
	self assert: promise isPending.
	self assert: report suspendedProcesses asArray equals: {process}.
	self assert: report pendingPromises asArray equals: {promise}.
	self assert: registry suspensionReport identicalTo: report]
			ensure: 
				[process terminate.
				promise cancelHard.
				semaphore
					signal;
					signal].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> suspendedWaiterLeavesMutexHeld [
	"A process waiting in Mutex>>#critical: while another process holds the mutex is suspended by #suspendAll, then terminated by #terminateSuspended. Its termination doesn't release the mutex it never entered: a second waiter can't enter until the holder leaves"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry mutex acquired release holder waiter waiterEntered second secondEntered report |
	registry := self newRegistry.
	mutex := Mutex new.
	acquired := Semaphore new.
	release := Semaphore new.
	waiterEntered := false.
	secondEntered := false.
	holder := [mutex critical: 
					[acquired signal.
					release wait]]
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples holder'.
	
	[self deny: (acquired waitTimeoutMilliseconds: 1000)
		description: 'The holder did not acquire the mutex'.
	waiter := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples waiter'
				do: [mutex critical: [waiterEntered := true]].
	self assert: waiter isWaiting.
	registry suspendAll.
	self assert: waiter isSuspended.
	report := registry terminateSuspended.
	self assert: waiter isTerminated.
	self assert: waiterEntered not.
	second := [mutex critical: [secondEntered := true]]
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples second waiter'.
	self assert: secondEntered not.
	self assert: second isWaiting.
	release signal.
	self waitFor: [secondEntered]
		description: 'The second waiter did not enter once the holder left'.
	self assert: report terminatedProcesses asArray equals: {waiter}]
			ensure: 
				[release signal.
				holder terminate.
				waiter ifNotNil: [waiter terminate].
				second ifNotNil: [second terminate]].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> terminateAllTerminatesProcessAndCancelsPromise [
	"Terminating all terminates a waiting process and cancels hard a pending promise, in a single round"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore process promise report |
	registry := self newRegistry.
	semaphore := Semaphore new.
	process := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples waiting'
				do: [semaphore wait].
	promise := registry registerPromise: [semaphore wait] asAsyncFuture await.
	
	[self assert: process isWaiting.
	self assert: promise isPending.
	report := registry terminateAll.
	self assert: process isTerminated.
	self assert: promise isCancelled.
	self assert: report terminatedProcesses asArray equals: {process}.
	self assert: report cancelledPromises asArray equals: {promise}.
	self assert: report survivors isEmpty.
	self assert: report errors isEmpty.
	self assert: report rounds equals: 1]
			ensure: 
				[process terminate.
				promise cancelHard.
				semaphore
					signal;
					signal].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> terminateSuspendedGivesUpBlockingUnwind [
	"A suspended process whose unwind block never ends doesn't block #terminateSuspended: it is given up after the termination timeout and reported as a survivor. It and its helper are lowered to the user background priority at most, so that an unwind block that keeps running can't starve other processes; a priority already below it is kept.
	The process unwinds at its helper's priority, one below the caller's, which #terminateSuspended raises to the user interrupt priority at least. The unwind block waits on a semaphore that only the clean-up signals"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore blocker process expectedPriority start elapsed report |
	registry := self newRegistry.
	registry terminationTimeout: 200 milliSeconds.
	semaphore := Semaphore new.
	blocker := Semaphore new.
	expectedPriority := Processor userBackgroundPriority
				min: ((Processor activePriority max: Processor userInterruptPriority) - 1
						max: 1).
	process := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples blocking unwind'
				do: [[semaphore wait] ensure: [blocker wait]].
	
	[registry suspendAll.
	start := Time millisecondClockValue.
	report := registry terminateSuspended.
	elapsed := Time millisecondsSince: start.
	self assert: elapsed < 2000.
	self assert: process isTerminated not.
	self assert: report survivors asArray equals: {process}.
	self assert: report terminatedProcesses isEmpty.
	self assert: report timeouts size equals: 1.
	self assert: report timeouts first key identicalTo: process.
	self assert: process priority equals: expectedPriority.
	self assert: report timeouts first value priority equals: expectedPriority]
			ensure: 
				[blocker signal.
				self waitFor: 
						[process isTerminated and: 
								[report isNil
									or: [report timeouts allSatisfy: [:each | each value isTerminated]]]]
					description: 'The blocked process or its helper did not end after the clean-up'].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> terminateSuspendedRunsUnwinds [
	"Terminating the suspended processes, phase 2 at image resume, terminates the processes suspended by #suspendAll, running their unwind blocks only then, and cancels the promises it recorded.
	A process registered by such an unwind block is terminated in a second round"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore priority unwound process child promise report |
	registry := self newRegistry.
	semaphore := Semaphore new.
	priority := Processor activePriority + 1.
	unwound := false.
	process := registry
				forkAt: priority
				named: 'GtRrProcessRegistryExamples waiting'
				do: 
					[[semaphore wait] ensure: 
							[unwound := true.
							child := registry
										forkAt: priority
										named: 'GtRrProcessRegistryExamples forked while terminating'
										do: [semaphore wait]]].
	promise := registry registerPromise: [semaphore wait] asAsyncFuture await.
	
	[registry suspendAll.
	self assert: unwound not.
	self assert: promise isPending.
	report := registry terminateSuspended.
	self assert: process isTerminated.
	self assert: unwound.
	self assert: child isTerminated.
	self assert: promise isCancelled.
	self assert: report rounds equals: 2.
	self assert: report terminatedProcesses asArray
		equals: 
			{process.
			child}.
	self assert: report cancelledPromises asArray equals: {promise}.
	self assert: report survivors isEmpty.
	self assert: registry suspensionReport suspendedProcesses isEmpty]
			ensure: 
				[process terminate.
				child ifNotNil: [child terminate].
				promise cancelHard.
				semaphore
					signal;
					signal].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> terminateSuspendedStopsAtBudget [
	"Phase 2 runs in the startup process, so it waits at most the termination budget in total. Each suspended process here has an unwind block that blocks until the clean-up: the first ones are given up after the termination timeout, and once the budget is used up the remaining ones aren't touched before #terminateSuspended returns. They are still suspended then, reported as leftovers and survivors, and handed to a background process, which terminates them shortly afterwards, once their unwind blocks can end.
	The example runs above the background process's priority, so that it sees the leftovers before they are terminated. The unwind blocks wait on a semaphore that only the clean-up signals"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore blocker blocked start elapsed report timedOut untouched originalPriority |
	originalPriority := Processor activePriority.
	Processor activeProcess
		priority: (originalPriority max: Processor userSchedulingPriority).
	registry := self newRegistry.
	registry
		terminationTimeout: 200 milliSeconds;
		terminationBudget: 500 milliSeconds.
	semaphore := Semaphore new.
	blocker := Semaphore new.
	blocked := (1 to: 5) collect: 
					[:index |
					registry
						forkAt: Processor activePriority + 1
						named: 'GtRrProcessRegistryExamples blocking unwind ' , index printString
						do: [[semaphore wait] ensure: [blocker wait]]].
	
	[registry suspendAll.
	start := Time millisecondClockValue.
	report := registry terminateSuspended.
	elapsed := Time millisecondsSince: start.
	self assert: elapsed >= 400.
	self assert: elapsed < 1500.
	timedOut := report timeouts collect: [:each | each key].
	untouched := blocked reject: [:each | timedOut includes: each].
	self assert: timedOut notEmpty.
	self assert: untouched notEmpty.
	self assert: (untouched
				allSatisfy: [:each | each isSuspended and: [each isTerminated not]]).
	self assert: report leftoverProcesses asIdentitySet
		equals: untouched asIdentitySet.
	self assert: report terminatedProcesses isEmpty.
	self assert: report survivors asIdentitySet equals: blocked asIdentitySet.
	blocked size timesRepeat: [blocker signal].
	self waitFor: [untouched allSatisfy: [:each | each isTerminated]]
		description: 'The background process did not terminate the leftovers']
			ensure: 
				[blocked size timesRepeat: [blocker signal].
				blocked do: [:each | each isTerminated ifFalse: [each terminate]].
				self waitFor: 
						[(blocked allSatisfy: [:each | each isTerminated]) and: 
								[report isNil
									or: [report timeouts allSatisfy: [:each | each value isTerminated]]]]
					description: 'The blocked processes or their helpers did not end after the clean-up'.
				Processor activeProcess priority: originalPriority].
	^report
]

{ #category : #accessing }
GtRrProcessRegistryExamples >> terminatedProcess [
	"Answer a process that is already terminated, which a registry registers but never acts on"
	<gtRrUnregisteredProcess>
	| process |
	process := [] newProcess.
	process terminate.
	^process
]

{ #category : #examples }
GtRrProcessRegistryExamples >> terminatedProcessIsGarbageCollected [
	"The registry holds its processes weakly: once a process has terminated and nothing else refers to it, it disappears from the registry"
	<gtExample>
	<return: #GtRrProcessRegistry>
	| registry process |
	registry := self newRegistry.
	process := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples finished'
				do: [].
	self assert: process isTerminated.
	self assert: (registry processes includes: process).
	process := nil.
	Smalltalk garbageCollect.
	self assert: registry processes isEmpty.
	^registry
]

{ #category : #examples }
GtRrProcessRegistryExamples >> terminationStopsAfterMaximumRounds [
	"Each terminated process forks a new registered one from its unwind block: terminating all gives up after the maximum number of rounds and reports the last one as a survivor"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore priority respawn spawn first report |
	registry := self newRegistry.
	semaphore := Semaphore new.
	priority := Processor activePriority + 1.
	respawn := true.
	spawn :=
			[registry
				forkAt: priority
				named: 'GtRrProcessRegistryExamples respawning'
				do: [[semaphore wait] ensure: [respawn ifTrue: [spawn value]]]].
	first := spawn value.
	
	[self assert: first isWaiting.
	report := registry terminateAll.
	self assert: report rounds
		equals: GtRrProcessRegistry maximumTerminationRounds.
	self assert: report terminatedProcesses size
		equals: GtRrProcessRegistry maximumTerminationRounds.
	self assert: report survivors size equals: 1.
	self assert: report survivors first isTerminated not]
			ensure: 
				[respawn := false.
				registry liveProcesses do: [:each | each terminate]].
	^report
]

{ #category : #accessing }
GtRrProcessRegistryExamples >> waitFor: aBlock description: aString [
	"Wait up to 2 seconds for aBlock to answer true, fail with aString otherwise"
	| deadline |
	deadline := DateAndTime now + 2 seconds.
	[aBlock value] whileFalse: 
			[DateAndTime now > deadline
				ifTrue: [^self assert: false description: aString].
			5 milliSeconds wait]
]

{ #category : #examples }
GtRrProcessRegistryExamples >> workForkedWhileTerminatingIsTerminated [
	"An unwind block of a terminated process forks a new registered process: terminating all finds it in a second round and terminates it too.
	The new process runs at a higher priority, so it gets to its wait, signalling childStarted just before, while the parent is still unwinding"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore priority childStarted parent child report |
	registry := self newRegistry.
	semaphore := Semaphore new.
	childStarted := Semaphore new.
	priority := Processor activePriority + 1.
	parent := registry
				forkAt: priority
				named: 'GtRrProcessRegistryExamples parent'
				do: 
					[[semaphore wait] ensure: 
							[child := registry
										forkAt: priority
										named: 'GtRrProcessRegistryExamples forked while terminating'
										do: 
											[childStarted signal.
											semaphore wait]]].
	
	[self assert: parent isWaiting.
	report := registry terminateAll.
	self assert: parent isTerminated.
	self assert: child notNil.
	self assert: childStarted isSignaled
		description: 'The forked process did not get to its wait before being terminated'.
	self assert: child isTerminated.
	self assert: report rounds equals: 2.
	self assert: report terminatedProcesses asArray
		equals: 
			{parent.
			child}.
	self assert: report survivors isEmpty]
			ensure: 
				[parent terminate.
				child ifNotNil: [child terminate]].
	^report
]

{ #category : #examples }
GtRrProcessRegistryExamples >> workRegisteredAfterSuspendAllIsLeftAlone [
	"Terminating the suspended processes only stops the work saved in the image: a process and a promise registered between #suspendAll and #terminateSuspended, e.g. by a later startup handler, are left alone"
	<gtExample>
	<return: #GtRrProcessRegistryTerminationReport>
	| registry semaphore saved later promise report |
	registry := self newRegistry.
	semaphore := Semaphore new.
	saved := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples saved'
				do: [semaphore wait].
	
	[registry suspendAll.
	later := registry
				forkAt: Processor activePriority + 1
				named: 'GtRrProcessRegistryExamples registered later'
				do: [semaphore wait].
	promise := registry registerPromise: [semaphore wait] asAsyncFuture await.
	report := registry terminateSuspended.
	self assert: saved isTerminated.
	self assert: later isWaiting.
	self assert: promise isPending.
	self assert: report terminatedProcesses asArray equals: {saved}.
	self assert: report cancelledPromises isEmpty.
	self assert: report survivors isEmpty.
	self assert: (registry processes includes: later).
	self assert: (registry promises includes: promise)]
			ensure: 
				[saved terminate.
				later ifNotNil: [later terminate].
				promise ifNotNil: [promise cancelHard].
				semaphore
					signal;
					signal;
					signal].
	^report
]
