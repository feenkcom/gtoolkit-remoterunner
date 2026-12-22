"
I weakly hold the processes and promises created by remote runner operations, so that they can be inspected and terminated, see {{gtMethod:GtRrProcessRegistry>>#terminateAll}}.
Fork processes with {{gtMethod:GtRrProcessRegistry class>>#forkAt:named:do:}} or {{gtMethod:GtRrProcessRegistry class>>#forkNamed:do:}}, which register them before they can run, and register promises answered by #await with {{gtMethod:GtRrProcessRegistry class>>#registerPromise:}}.
At image resume I stop the work saved in the image in two phases: early in the startup, before Delay, I suspend the registered processes and record the pending promises, see {{gtMethod:GtRrProcessRegistry class>>#startUp:}}; once Delay runs, {{gtMethod:GtRemoteRunner class>>#startUp:}} has me terminate those processes and cancel those promises synchronously, in the startup process, see {{gtMethod:GtRrProcessRegistry class>>#terminateSuspended}}, which can be called from elsewhere as well.
Between the two phases the suspended processes are held strongly; if phase 2 never runs, they are never terminated and their unwind blocks never run. Only the startup handlers between the two phases, before GtRemoteRunner, run while the suspended processes may hold locks; the later ones run after phase 2, which terminates first the processes suspended inside me, so they can register processes.
Phase 2 waits at most {{gtMethod:GtRrProcessRegistry>>#terminationTimeout}} per entry and {{gtMethod:GtRrProcessRegistry>>#terminationBudget}} in total: once the budget is used up, the remaining suspended processes stay suspended and never run, and the remaining promises are not cancelled; they are reported as survivors.
The class side delegates to the unique instance. Terminated processes and unreferenced promises are dropped by the garbage collector.
Terminating a registered process runs only its unwind blocks, not its #on:do: handlers or the code after them, so the shutdown bookkeeping of terminated work (state, gates, announcements) is not performed on resume; the termination rounds of phase 2 also terminate the work registered while they run.
"
Class {
	#name : #GtRrProcessRegistry,
	#superclass : #Object,
	#instVars : [
		'mutex',
		'processes',
		'promises',
		'processesSinceMark',
		'promisesSinceMark',
		'suspensionReport',
		'terminationTimeout',
		'terminationBudget'
	],
	#classVars : [
		'UniqueInstance'
	],
	#category : #'RemoteRunner-Runner-State'
}

{ #category : #private }
GtRrProcessRegistry class >> creationSelectorsAndRegistrations [
	"Answer the selectors that create a process or a promise without starting it, each with the selector that registers what it creates"
	| registrations |
	registrations := Dictionary new.
	#(#newProcess #newProcessWith:)
		do: [:each | registrations at: each put: #registerProcess:].
	#(#asAsyncPromise #asAsyncPromiseWithLowPriority #asAsyncPromiseWithPriority:inCustomGroup: #asAsyncPromiseWithUserBackgroundPriority #await #await: #awaitInLepiterWorker #awaitInLepiterWorkerWithErrorHandler: #awaitWithLowPriority #awaitWithPassExceptionHandler #awaitWithPriority:inCustomGroup: #awaitWithUserBackgroundPriority #awaitWithUserBackgroundPriorityInCustomGroup:)
		do: [:each | registrations at: each put: #registerPromise:].
	^registrations
]

{ #category : #defaults }
GtRrProcessRegistry class >> defaultTerminationBudget [
	"Answer how long #terminateSuspended may wait in total for its terminations and cancellations, see GtRrProcessRegistry>>#terminationBudget"
	^5 seconds
]

{ #category : #defaults }
GtRrProcessRegistry class >> defaultTerminationTimeout [
	"Answer how long terminating a process or cancelling a promise may take before it is given up and reported as a survivor"
	^1 second
]

{ #category : #private }
GtRrProcessRegistry class >> emitPhase: aString report: aReport [
	"Emit a GtRrProcessRegistrySignal for aReport. An error while building or emitting the signal, e.g. from a failing logger, is ignored, so that it can't stop the startup"
	[(GtRrProcessRegistrySignal phase: aString report: aReport) emit]
		on: Error
		do: [:ex | ex return: nil]
]

{ #category : #registering }
GtRrProcessRegistry class >> forkAt: aPriority named: aString do: aBlock [
	^self uniqueInstance forkAt: aPriority named: aString do: aBlock
]

{ #category : #registering }
GtRrProcessRegistry class >> forkNamed: aString do: aBlock [
	^self uniqueInstance forkNamed: aString do: aBlock
]

{ #category : #private }
GtRrProcessRegistry class >> forkingSelectors [
	"Answer the selectors that create a process and start it at once"
	^#(#fork #forkAt: #forkNamed: #forkAt:named: #on:fork: #on:fork:return:)
]

{ #category : #'class initialization' }
GtRrProcessRegistry class >> initialize [
	"Create the unique instance eagerly, so that concurrent first registrations can't create two. Initializing again, e.g. when the package is reloaded, keeps the existing instance and its registrations.
	Register the receiver in the startup list before Delay, see #startUp:"
	UniqueInstance ifNil: [UniqueInstance := self new].
	SessionManager default registerSystemClassNamed: self name
		atPriority: self startupPriority
]

{ #category : #private }
GtRrProcessRegistry class >> isNode: aNode argumentOf: aSelector [
	| parent |
	parent := aNode parent.
	^parent isMessage and: 
			[parent selector = aSelector
				and: [parent arguments anySatisfy: [:each | each == aNode]]]
]

{ #category : #private }
GtRrProcessRegistry class >> isNode: aMessageNode registeredBy: aSelector in: aMethodNode [
	"Answer whether the value of aMessageNode is passed as the argument of a send of aSelector in aMethodNode.
	The value is followed up through assignments, also chained ones, and cascades on aMessageNode that end with #yourself, e.g. `self registerProcess: ([] newProcess priority: 30; yourself)` or `self registerProcess: (process := [] newProcess)`. It is registered if the outermost of these is the argument, or if a variable assigned on the way is.
	Variables are matched by name: neither their scope nor the order of the sends is checked, so a temporary that is reassigned, or registered only after #resume, isn't detected.
	Any receiver of aSelector counts, on purpose: the examples register in registry instances, not only in the class"
	| node wrapper variableNames |
	node := aMessageNode.
	variableNames := OrderedCollection new.
	[(wrapper := self valueWrapperOf: node) notNil] whileTrue: 
			[wrapper isAssignment ifTrue: [variableNames add: wrapper variable name].
			node := wrapper].
	(self isNode: node argumentOf: aSelector) ifTrue: [^true].
	^aMethodNode allChildren anySatisfy: 
			[:each |
			each isVariable and: 
					[(variableNames includes: each name)
						and: [self isNode: each argumentOf: aSelector]]]
]

{ #category : #private }
GtRrProcessRegistry class >> isSkippedByCreationSiteCheck: aCompiledMethod [
	^(aCompiledMethod hasPragmaNamed: #gtExample)
		or: [aCompiledMethod methodClass instanceSide == self]
]

{ #category : #defaults }
GtRrProcessRegistry class >> maximumTerminationRounds [
	"Answer how many times #terminateAll looks again for entries registered while it was terminating the previous ones, e.g. by an unwind block"
	^5
]

{ #category : #checking }
GtRrProcessRegistry class >> methodsOfPackagesNamed: aCollectionOfPackageNames [
	"Answer the methods checked in the packages named in aCollectionOfPackageNames: the methods of their classes on both sides and their extension methods. An unknown package name is an error"
	^aCollectionOfPackageNames flatCollect: 
			[:each |
			(self packageOrganizer packageNamed: each
				ifAbsent: [self error: 'Unknown package: ' , each]) methods]
]

{ #category : #accessing }
GtRrProcessRegistry class >> processes [
	^self uniqueInstance processes
]

{ #category : #accessing }
GtRrProcessRegistry class >> promises [
	^self uniqueInstance promises
]

{ #category : #registering }
GtRrProcessRegistry class >> registerProcess: aProcess [
	^self uniqueInstance registerProcess: aProcess
]

{ #category : #registering }
GtRrProcessRegistry class >> registerPromise: anAsyncPromise [
	^self uniqueInstance registerPromise: anAsyncPromise
]

{ #category : #checking }
GtRrProcessRegistry class >> registeredPackageNames [
	"Answer the names of the packages checked by #unregisteredProcessCreators: the results of the class-side methods with the <gtRrProcessRegistryPackages> pragma, which other packages can add as extension methods"
	^((Pragma allNamed: #gtRrProcessRegistryPackages in: self class)
		flatCollect: [:each | self perform: each methodSelector]) asSet
		asArray sorted
]

{ #category : #checking }
GtRrProcessRegistry class >> remoteRunnerPackageNames [
	"Answer the core packages checked by #unregisteredProcessCreators"
	<gtRrProcessRegistryPackages>
	^
	{'RemoteRunner'.
	'RemoteRunner-MQ'}
]

{ #category : #'system startup' }
GtRrProcessRegistry class >> startUp: resuming [
	"Phase 1 of stopping the work saved in the image: when the image starts, suspend the registered processes, see #suspendAll.
	This runs before Delay is started and before files are reopened: nothing is logged here, the report is logged by #terminateSuspended"
	resuming ifTrue: [self uniqueInstance suspendAll]
]

{ #category : #defaults }
GtRrProcessRegistry class >> startupPriority [
	"Answer the priority of the receiver in the system category of the startup list: after SmallInteger and SessionAccessModeResolver (10), before Delay (20), so that registered processes are suspended before Delay restarts their waits"
	^15
]

{ #category : #actions }
GtRrProcessRegistry class >> terminateAll [
	^self uniqueInstance terminateAll
]

{ #category : #actions }
GtRrProcessRegistry class >> terminateSuspended [
	"Phase 2 of stopping the work saved in the image, called from GtRemoteRunner class>>#startUp: once Delay runs: terminate the processes suspended by #startUp: and cancel the promises, see GtRrProcessRegistry>>#terminateSuspended.
	Log the reports of both phases as GtRrProcessRegistrySignals. Answer the termination report"
	| registry suspension termination |
	registry := self uniqueInstance.
	suspension := registry suspensionReport.
	termination := registry terminateSuspended.
	self emitPhase: 'Suspended at startup' report: suspension.
	self emitPhase: 'Terminated after startup' report: termination.
	^termination
]

{ #category : #accessing }
GtRrProcessRegistry class >> uniqueInstance [
	^UniqueInstance ifNil: [ UniqueInstance := self new ]
]

{ #category : #private }
GtRrProcessRegistry class >> unregisteredCreationNodesIn: aMethodNode [
	"Answer the message nodes of aMethodNode that create a process or a promise without registering it, in the order of the source, see #unregisteredProcessCreatorsInMethodNodes:.
	#allChildren answers the receiver of a cascade once per message of the cascade: each node is answered once"
	| registrations seen |
	registrations := self creationSelectorsAndRegistrations.
	seen := IdentitySet new.
	^aMethodNode allChildren select: 
			[:each |
			(seen includes: each) not and: 
					[seen add: each.
					each isMessage and: 
							[(self forkingSelectors includes: each selector) or: 
									[(registrations includesKey: each selector) and: 
											[(self
												isNode: each
												registeredBy: (registrations at: each selector)
												in: aMethodNode) not]]]]]
]

{ #category : #checking }
GtRrProcessRegistry class >> unregisteredProcessCreators [
	"Answer the methods of the #registeredPackageNames that create processes or promises without registering them, see #unregisteredProcessCreatorsInMethods:"
	^self unregisteredProcessCreatorsIn: self registeredPackageNames
]

{ #category : #checking }
GtRrProcessRegistry class >> unregisteredProcessCreatorsIn: aCollectionOfPackageNames [
	"Answer the methods of the packages named in aCollectionOfPackageNames, see #methodsOfPackagesNamed:, that create processes or promises without registering them, see #unregisteredProcessCreatorsInMethods:"
	^self unregisteredProcessCreatorsInMethods: (self
				methodsOfPackagesNamed: aCollectionOfPackageNames)
]

{ #category : #checking }
GtRrProcessRegistry class >> unregisteredProcessCreatorsInMethodNodes: aCollectionOfMethodNodes [
	"Answer a GtRrUnregisteredProcessCreator for each of aCollectionOfMethodNodes that creates a process or a promise without registering it:
	- a send of the fork family, see #forkingSelectors, is always reported: the process may run before it is registered, even in `self registerProcess: [] fork`. Use #forkNamed:do: or #forkAt:named:do: instead;
	- a send of #creationSelectorsAndRegistrations, e.g. #newProcess or #await, is reported unless it is the argument of the matching registration, e.g. #registerProcess:, or is assigned to a variable that the same method passes to that registration.
	Methods with the <gtRrUnregisteredProcess> pragma are skipped: they create processes or promises that must stay unregistered on purpose, e.g. while the registry's mutex may be held by a suspended process.
	Scheduling with #schedule:, e.g. on a TaskAtQueue, isn't checked"
	^((aCollectionOfMethodNodes
		reject: [:each | each hasPragmaNamed: #gtRrUnregisteredProcess]) collect: 
				[:each |
				GtRrUnregisteredProcessCreator methodNode: each
					nodes: (self unregisteredCreationNodesIn: each)])
		select: [:each | each nodes notEmpty]
]

{ #category : #checking }
GtRrProcessRegistry class >> unregisteredProcessCreatorsInMethods: aCollectionOfCompiledMethods [
	"Answer a GtRrUnregisteredProcessCreator for each of aCollectionOfCompiledMethods that creates a process or a promise without registering it, see #unregisteredProcessCreatorsInMethodNodes:.
	Methods with the <gtExample> pragma and the methods of the receiver, which implement the helpers, are skipped"
	^self
		unregisteredProcessCreatorsInMethodNodes: ((aCollectionOfCompiledMethods
				reject: [:each | self isSkippedByCreationSiteCheck: each])
					collect: [:each | each ast])
]

{ #category : #private }
GtRrProcessRegistry class >> valueWrapperOf: aNode [
	"Answer the parent node that answers the value of aNode: an assignment of aNode, or a cascade on aNode whose last message is #yourself. Answer nil if there is none.
	A cascade that sends #resume isn't one: it starts the process before it can be registered"
	| parent cascade |
	parent := aNode parent.
	(parent isAssignment and: [parent value == aNode]) ifTrue: [^parent].
	(parent isMessage and: [parent parent isCascade]) ifFalse: [^nil].
	cascade := parent parent.
	^(cascade receiver == aNode and: 
			[cascade messages last selector = #yourself
				and: [cascade messages noneSatisfy: [:each | each selector = #resume]]])
		ifTrue: [cascade]
		ifFalse: [nil]
]

{ #category : #private }
GtRrProcessRegistry >> cancelPromise: anAsyncPromise reportingTo: aReport [
	"Cancel anAsyncPromise hard, see #run:for:reportingTo:ifDone:ifTimedOut:. If it doesn't end in time, only the helper's priority is lowered: the process of the promise's worker is left as it is.
	If the budget of aReport is used up, only record anAsyncPromise as a leftover"
	aReport isPastDeadline
		ifTrue: [^aReport addLeftoverPromise: anAsyncPromise].
	self
		run: [anAsyncPromise cancelHard]
		for: anAsyncPromise
		reportingTo: aReport
		ifDone: [aReport addCancelledPromise: anAsyncPromise]
		ifTimedOut: []
]

{ #category : #private }
GtRrProcessRegistry >> entriesOf: aWeakSet [
	"Answer a copy of aWeakSet, taken under the mutex if it is free.
	If the mutex is held, copy without it rather than wait: its owner may be a process suspended by #suspendAll, or one stuck while being terminated, and suspending and terminating must not wait for the processes they stop"
	^mutex tryEnterCritical: [aWeakSet asArray] ifLocked: [aWeakSet asArray]
]

{ #category : #registering }
GtRrProcessRegistry >> forkAt: aPriority named: aString do: aBlock [
	"Answer a new process running aBlock at aPriority, named aString.
	The process is registered before it is resumed, so it is in the receiver before it can run"
	| process |
	process := aBlock newProcess.
	process
		priority: aPriority;
		name: aString.
	self registerProcess: process.
	process resume.
	^process
]

{ #category : #registering }
GtRrProcessRegistry >> forkNamed: aString do: aBlock [
	"Answer a new registered process running aBlock at the active priority, named aString, see #forkAt:named:do:"
	^self
		forkAt: Processor activePriority
		named: aString
		do: aBlock
]

{ #category : #ui }
GtRrProcessRegistry >> gtProcessesFor: aView [
	<gtView>
	^(aView columnedList)
		title: 'Processes';
		priority: 10;
		items: 
				[(self entriesOf: processes) sorted: [:a :b | a priority >= b priority]];
		column: 'Name' text: [:each | each name ifNil: ['']];
		column: 'Priority'
			text: [:each | each priority]
			width: 60;
		column: 'State'
			text: [:each | each state]
			width: 100;
		actionUpdateButton
]

{ #category : #ui }
GtRrProcessRegistry >> gtPromisesFor: aView [
	<gtView>
	^(aView columnedList)
		title: 'Promises';
		priority: 20;
		items: [self entriesOf: promises];
		column: 'Promise' text: [:each | each printString];
		column: 'State'
			text: [:each | self stateNameOfPromise: each]
			width: 100;
		actionUpdateButton
]

{ #category : #initialization }
GtRrProcessRegistry >> initialize [
	super initialize.
	mutex := Mutex new.
	processes := WeakIdentitySet new.
	promises := WeakIdentitySet new.
	processesSinceMark := WeakIdentitySet new.
	promisesSinceMark := WeakIdentitySet new.
	suspensionReport := GtRrProcessRegistryTerminationReport new.
	terminationTimeout := self class defaultTerminationTimeout.
	terminationBudget := self class defaultTerminationBudget
]

{ #category : #private }
GtRrProcessRegistry >> isInsideReceiver: aProcess [
	"Answer whether aProcess is suspended in a method of the receiver, e.g. in #registerProcess:, where it may own the mutex"
	| context |
	context := aProcess suspendedContext.
	[context isNil] whileFalse: 
			[context receiver == self ifTrue: [^true].
			context := context sender].
	^false
]

{ #category : #private }
GtRrProcessRegistry >> isTakingSnapshot: aProcess [
	"Answer whether aProcess waits in SessionManager>>#snapshot:andQuit: for the snapshot, which runs in another process, to end.
	The image resumes in aProcess: once the startup list has run, it runs the deferred startup actions, e.g. the command line handler that starts a worker, so it must not be suspended"
	| snapshotMethod context |
	snapshotMethod := SessionManager >> #snapshot:andQuit:.
	context := aProcess suspendedContext.
	[context isNil] whileFalse: 
			[context method == snapshotMethod ifTrue: [^true].
			context := context sender].
	^false
]

{ #category : #accessing }
GtRrProcessRegistry >> liveProcesses [
	"Answer the registered processes that aren't terminated, except the active process"
	^self liveProcessesIn: processes
]

{ #category : #private }
GtRrProcessRegistry >> liveProcessesIn: aWeakSet [
	^(self entriesOf: aWeakSet)
		reject: [:each | each isTerminated or: [each == Processor activeProcess]]
]

{ #category : #accessing }
GtRrProcessRegistry >> livePromises [
	"Answer the registered promises that aren't settled"
	^self livePromisesIn: promises
]

{ #category : #private }
GtRrProcessRegistry >> livePromisesIn: aWeakSet [
	^(self entriesOf: aWeakSet) reject: [:each | each isSettled]
]

{ #category : #private }
GtRrProcessRegistry >> markRegistrations [
	"Start recording the processes and promises registered from now on, see #terminateSuspended.
	This doesn't take the mutex: its owner may be a process suspended by #suspendAll. Both sets are built first and then assigned back to back, so a registration sees either the old or the new ones"
	| newProcesses newPromises |
	newProcesses := WeakIdentitySet new.
	newPromises := WeakIdentitySet new.
	processesSinceMark := newProcesses.
	promisesSinceMark := newPromises
]

{ #category : #printing }
GtRrProcessRegistry >> printOn: aStream [
	super printOn: aStream.
	aStream
		<< '(';
		print: (self entriesOf: processes) size;
		<< ' processes, ';
		print: (self entriesOf: promises) size;
		<< ' promises)'
]

{ #category : #accessing }
GtRrProcessRegistry >> processes [
	"Answer a copy of the registered processes that haven't been garbage collected"
	^mutex critical: [processes asArray]
]

{ #category : #accessing }
GtRrProcessRegistry >> promises [
	"Answer a copy of the registered promises that haven't been garbage collected"
	^mutex critical: [promises asArray]
]

{ #category : #registering }
GtRrProcessRegistry >> registerProcess: aProcess [
	"Hold aProcess weakly, so that #terminateAll can terminate it. Registering it again does nothing. Answer aProcess"
	mutex critical: 
			[processes add: aProcess.
			processesSinceMark add: aProcess].
	^aProcess
]

{ #category : #registering }
GtRrProcessRegistry >> registerPromise: anAsyncPromise [
	"Hold anAsyncPromise, e.g. an AsyncFuturePromise answered by #await, weakly, so that #terminateAll can cancel it. Registering it again does nothing. Answer anAsyncPromise"
	mutex critical: 
			[promises add: anAsyncPromise.
			promisesSinceMark add: anAsyncPromise].
	^anAsyncPromise
]

{ #category : #private }
GtRrProcessRegistry >> restoreWaitingContextsOf: aSuspensionReport [
	"Prepare the processes suspended while waiting, e.g. in Semaphore>>#critical:, for their termination, as Process>>#doTerminationFromAnotherProcess does when it suspends them itself: terminating an already suspended process gets no list from #suspend, and would leave the critical section as if it had been entered, releasing a semaphore held by another process.
	Only processes that are still suspended are prepared"
	aSuspensionReport waitingLists keysAndValuesDo: 
			[:aProcess :aList |
			aProcess isSuspended
				ifTrue: 
					[aProcess suspendedContext: (aList
								handleProcessTerminationOfWaitingContext: aProcess suspendedContext)]]
]

{ #category : #private }
GtRrProcessRegistry >> run: anActionBlock for: anEntry reportingTo: aReport ifDone: aDoneBlock ifTimedOut: aTimedOutBlock [
	"Evaluate anActionBlock, which terminates or cancels anEntry, in a helper process one priority below the active one, and wait for it at most #terminationTimeout, or what is left of the budget of aReport if that is shorter, see GtRrProcessRegistryTerminationReport>>#budget:.
	The terminated process runs its unwind blocks at the helper's priority, so the caller wakes up at the timeout even if they never end.
	If it times out, record anEntry with the helper in aReport, lower the helper's priority to the user background priority at most, never raising it, and evaluate aTimedOutBlock. Otherwise record the error signalled by anActionBlock, if any, or else evaluate aDoneBlock.
	Only the caller writes to aReport: a helper that ends after the timeout doesn't"
	| finished error helper |
	finished := Semaphore new.
	helper := 
			[[anActionBlock value] on: Error do: [:anError | error := anError].
			finished signal]
					newProcess.
	helper
		priority: (Processor activePriority - 1 max: 1);
		name: 'GtRrProcessRegistry termination helper'.
	helper resume.
	(finished
		waitTimeoutMilliseconds: (aReport waitTimeFor: terminationTimeout)
				asMilliSeconds)
			ifTrue: 
				[aReport addTimeoutOf: anEntry helper: helper.
				helper priority: (Processor userBackgroundPriority min: helper priority).
				^aTimedOutBlock value].
	error ifNotNil: [^aReport addError: error of: anEntry].
	aDoneBlock value
]

{ #category : #printing }
GtRrProcessRegistry >> stateNameOfPromise: anAsyncPromise [
	anAsyncPromise isCancelled ifTrue: [^'cancelled'].
	anAsyncPromise isFulfilled ifTrue: [^'fulfilled'].
	anAsyncPromise isRejected ifTrue: [^'rejected'].
	^'pending'
]

{ #category : #actions }
GtRrProcessRegistry >> suspendAll [
	"Phase 1 of stopping the work saved in the image, early in the startup: suspend every registered process that isn't terminated, except the active process and the process that saved the image, see #isTakingSnapshot:, and record the promises that aren't settled.
	This doesn't run unwind blocks, doesn't wait and doesn't use Delay. The promises are only cancelled by #terminateSuspended: cancelling one hard waits for the promise's and its worker's monitors, and has the worker run the future's unwind blocks.
	The report keeps the list each process was waiting on, see #restoreWaitingContextsOf:. Keep the report, see #suspensionReport, and answer it"
	| report |
	report := GtRrProcessRegistryTerminationReport new.
	(self liveProcesses reject: [:each | self isTakingSnapshot: each])
		do: [:each | self suspendProcess: each reportingTo: report].
	self livePromises do: [:each | report addPendingPromise: each].
	suspensionReport := report.
	^report
]

{ #category : #private }
GtRrProcessRegistry >> suspendProcess: aProcess reportingTo: aReport [
	
	[| list |
	list := aProcess suspend.
	aReport addSuspendedProcess: aProcess waitingOn: list]
			on: Error
			do: [:anError | aReport addError: anError of: aProcess]
]

{ #category : #accessing }
GtRrProcessRegistry >> suspensionReport [
	"Answer the report of the last #suspendAll, until #terminateSuspended. It holds the suspended processes strongly, so that they aren't garbage collected before their unwind blocks run"
	^suspensionReport
]

{ #category : #actions }
GtRrProcessRegistry >> terminateAll [
	"Cancel hard every registered promise that isn't settled, and terminate every registered process that isn't terminated, except the active process.
	Only the active process is excluded: don't call this from within the work of a registered promise, as cancelling the promise would terminate the caller.
	Terminating runs unwind blocks, which may register new processes or promises: these are cancelled and terminated in a further round, up to the class-side #maximumTerminationRounds.
	Each termination and cancellation runs in a helper process and is given up after #terminationTimeout, so that an unwind block that never ends can't block the caller.
	The mutex is held only to copy the entries, never while cancelling or terminating.
	Answer a GtRrProcessRegistryTerminationReport"
	^self
		terminateProcesses: #()
		cancelPromises: #()
		thenLiveIn: processes
		and: promises
]

{ #category : #private }
GtRrProcessRegistry >> terminateLeftoversOf: aReport [
	"Once the budget of aReport is used up, terminate its leftovers in a background process at the user background priority, so that they don't keep their locks: first cancel the promises hard, then terminate the processes, whose waiting contexts are already restored, one by one with the normal timeout each, see #cancelPromise:reportingTo: and #terminateProcess:reportingTo:. Log what it did as a GtRrProcessRegistrySignal.
	The process isn't registered: it must not be terminated by the next #terminateAll. Answer it, or nil if there are no leftovers"
	| leftoverPromises leftoverProcesses |
	leftoverPromises := aReport leftoverPromises asArray.
	leftoverProcesses := aReport leftoverProcesses asArray.
	(leftoverPromises isEmpty and: [leftoverProcesses isEmpty]) ifTrue: [^nil].
	^
	[| report |
	report := GtRrProcessRegistryTerminationReport new.
	(leftoverPromises reject: [:each | each isSettled])
		do: [:each | self cancelPromise: each reportingTo: report].
	(leftoverProcesses reject: [:each | each isTerminated])
		do: [:each | self terminateProcess: each reportingTo: report].
	self class emitPhase: 'Terminated in the background after startup'
		report: report]
			forkAt: Processor userBackgroundPriority
			named: 'GtRrProcessRegistry leftover termination'
]

{ #category : #private }
GtRrProcessRegistry >> terminateProcess: aProcess reportingTo: aReport [
	"Terminate aProcess, see #run:for:reportingTo:ifDone:ifTimedOut:. If its unwind blocks don't end in time, lower its priority to the user background priority at most, so that an unwind block that keeps running doesn't starve the other processes. A process already below it is never raised.
	If the budget of aReport is used up, only record aProcess as a leftover"
	aReport isPastDeadline ifTrue: [^aReport addLeftoverProcess: aProcess].
	self
		run: [aProcess terminate]
		for: aProcess
		reportingTo: aReport
		ifDone: [aReport addTerminatedProcess: aProcess]
		ifTimedOut: 
			[aProcess
				priority: (Processor userBackgroundPriority min: aProcess priority)]
]

{ #category : #private }
GtRrProcessRegistry >> terminateProcesses: someProcesses cancelPromises: somePromises skipping: aHandledSet reportingTo: aReport [
	"Terminate someProcesses and cancel somePromises that aren't in aHandledSet, as one round, and add them to it. Answer false if there were none"
	| roundPromises roundProcesses |
	roundPromises := somePromises reject: [:each | aHandledSet includes: each].
	roundProcesses := someProcesses
				reject: [:each | aHandledSet includes: each].
	(roundPromises isEmpty and: [roundProcesses isEmpty]) ifTrue: [^false].
	aReport incrementRounds.
	aHandledSet
		addAll: roundProcesses;
		addAll: roundPromises.
	roundProcesses
		do: [:each | self terminateProcess: each reportingTo: aReport].
	roundPromises do: [:each | self cancelPromise: each reportingTo: aReport].
	^true
]

{ #category : #private }
GtRrProcessRegistry >> terminateProcesses: someProcesses cancelPromises: somePromises thenLiveIn: aProcessSet and: aPromiseSet [
	"Terminate someProcesses and cancel somePromises in a first round, then the live entries of aProcessSet and aPromiseSet in further rounds, see #terminateAll, without a budget"
	^self
		terminateProcesses: someProcesses
		cancelPromises: somePromises
		thenLiveIn: aProcessSet
		and: aPromiseSet
		reportingTo: GtRrProcessRegistryTerminationReport new
]

{ #category : #private }
GtRrProcessRegistry >> terminateProcesses: someProcesses cancelPromises: somePromises thenLiveIn: aProcessSet and: aPromiseSet reportingTo: aReport [
	"Terminate someProcesses and cancel somePromises in a first round, then the live entries of aProcessSet and aPromiseSet in further rounds, see #terminateAll, within the budget of aReport, if any. A promise cancelled hard isn't a survivor even if it isn't settled yet: its worker may settle it only once the caller yields. Answer aReport"
	| handled |
	handled := IdentitySet new.
	self
		terminateProcesses: (someProcesses reject: [:each | each isTerminated])
		cancelPromises: (somePromises reject: [:each | each isSettled])
		skipping: handled
		reportingTo: aReport.
	
	[aReport rounds < self class maximumTerminationRounds and: 
			[self
				terminateProcesses: (self liveProcessesIn: aProcessSet)
				cancelPromises: (self livePromisesIn: aPromiseSet)
				skipping: handled
				reportingTo: aReport]]
			whileTrue.
	aReport
		survivors: (((somePromises reject: [:each | each isSettled])
				, (self livePromisesIn: aPromiseSet)
					reject: [:each | aReport cancelledPromises identityIncludes: each])
					, (someProcesses reject: [:each | each isTerminated])
					, (self liveProcessesIn: aProcessSet)) asIdentitySet
				asArray.
	^aReport
]

{ #category : #actions }
GtRrProcessRegistry >> terminateSuspended [
	"Phase 2 of stopping the work saved in the image, run synchronously in the startup process by GtRemoteRunner class>>#startUp:, once Delay runs: terminate the processes suspended by #suspendAll, which runs their unwind blocks, and cancel the promises it recorded. In further rounds, terminate and cancel only what is registered from now on, e.g. by those unwind blocks: work registered between #suspendAll and now, e.g. by a later startup handler, is left alone.
	The active process runs at the user interrupt priority at least meanwhile, so that the helpers run at a predictable priority whatever process saved the image; its priority is restored afterwards, and never lowered.
	The suspended processes go first, those suspended inside the receiver, which may own the mutex, before the others, and nothing takes the mutex with #critical: before they are terminated: their termination releases it, as releasing the mutex is the first unwind block of a process inside the receiver. So once this returns, the startup handlers after GtRemoteRunner can register processes.
	Each entry may take #terminationTimeout, and all of them together #terminationBudget, so this returns within about the budget: once it is used up, the remaining suspended processes and promises are recorded in the report as leftovers, see GtRrProcessRegistryTerminationReport>>#leftoverProcesses, and as survivors, and handed to a background process at the user background priority, which cancels the promises and terminates the processes afterwards, see #terminateLeftoversOf:.
	The suspended processes are held strongly by the suspension report until now: if this is never called, they are never terminated and their unwind blocks never run.
	The recorded promises aren't stopped until now: their future workers may run in between, once the startup process yields.
	Answer a GtRrProcessRegistryTerminationReport"
	| activeProcess priority |
	activeProcess := Processor activeProcess.
	priority := activeProcess priority.
	activeProcess priority: (priority max: Processor userInterruptPriority).
	^[self terminateSuspendedWithinBudget]
		ensure: [activeProcess priority: priority]
]

{ #category : #private }
GtRrProcessRegistry >> terminateSuspendedWithinBudget [
	"See #terminateSuspended"
	| suspension suspended report |
	suspension := suspensionReport.
	suspensionReport := GtRrProcessRegistryTerminationReport new.
	self markRegistrations.
	self restoreWaitingContextsOf: suspension.
	suspended := suspension suspendedProcesses asArray.
	report := GtRrProcessRegistryTerminationReport new.
	report budget: terminationBudget.
	self
		terminateProcesses: (suspended
				select: [:each | self isInsideReceiver: each])
					, (suspended reject: [:each | self isInsideReceiver: each])
		cancelPromises: suspension pendingPromises asArray
		thenLiveIn: processesSinceMark
		and: promisesSinceMark
		reportingTo: report.
	self terminateLeftoversOf: report.
	^report
]

{ #category : #accessing }
GtRrProcessRegistry >> terminationBudget [
	"Answer how long #terminateSuspended may wait in total, phase 2 running in the startup process: once it is used up, the remaining suspended processes are left suspended and the remaining promises aren't cancelled, and all are reported as survivors"
	^terminationBudget
]

{ #category : #accessing }
GtRrProcessRegistry >> terminationBudget: aDuration [
	terminationBudget := aDuration
]

{ #category : #accessing }
GtRrProcessRegistry >> terminationTimeout [
	"Answer how long terminating a process or cancelling a promise may take before it is given up and reported as a survivor"
	^terminationTimeout
]

{ #category : #accessing }
GtRrProcessRegistry >> terminationTimeout: aDuration [
	terminationTimeout := aDuration
]
