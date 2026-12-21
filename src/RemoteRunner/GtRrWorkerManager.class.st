"
I manage the runner's pool of local worker processes. The watchdog reserves worker indices and records process state within sharedAccess. It starts processes, reads worker logs, and makes deferred announcements outside sharedAccess.

With automatic restart on, I stop replacing failed workers when the failures in {{gtMethod:GtRrWorkerManager>>failureWindow}} reach {{gtMethod:GtRrWorkerManager>>maxFailures}}. A failed spawn or an unplanned exit before a worker is first assigned a task counts as a failure. The watchdog can still replace workers that the runner stopped deliberately or that it assigned a task, up to the pool size. The task retry strategy handles a worker that exits while running a task. {{gtMethod:GtRrWorkerManager>>retryWorkerStartup}} clears the recorded failures, resets the restart stop flag, and wakes the watchdog only when the manager is running and restarts have stopped. Automatic restart must still be enabled to replace failed workers.

The Restarts view ({{gtMethod:GtRrWorkerManager>>gtRestartsFor:}}) shows the budget and offers a Retry worker startup button. The Failures view ({{gtMethod:GtRrWorkerManager>>gtFailuresFor:}}) shows the failures counted against the budget and opens a worker's log when available.
"
Class {
	#name : #GtRrWorkerManager,
	#superclass : #Object,
	#instVars : [
		'remoteIpAddress',
		'watchDog',
		'autoRestart',
		'watchdogSemaphore',
		'processes',
		'remoteRunner',
		'workerIndex',
		'changesSync',
		'workerCountCalculator',
		'state',
		'connectionStrategyId',
		'workerClassName',
		'currentSession',
		'additionalArguments',
		'changesFile',
		'settings',
		'vmArguments',
		'logPrefix',
		'failures',
		'restartsStopped',
		'stoppedWorkerIndices',
		'processIndices',
		'taskedWorkerIndices',
		'processFactory',
		'pendingStarts',
		'pendingAnnouncements',
		'watchdogRun',
		'watchdogActive',
		'reservations',
		'announcementMutex',
		'failureWindow',
		'maxFailures',
		'watchdogPeriod'
	],
	#classVars : [
		'SharedAccess'
	],
	#category : #'RemoteRunner-Runner-Workers'
}

{ #category : #accessing }
GtRrWorkerManager class >> sharedAccess [

	^ SharedAccess ifNil: [ SharedAccess := Mutex new ]
]

{ #category : #accessing }
GtRrWorkerManager >> addArguments: aCollection [

	additionalArguments addAll: aCollection
]

{ #category : #private }
GtRrWorkerManager >> addFailure: anAssociation [
	"Add a failure (exit time -> worker index).
	Once the restarts are stopped the failures are frozen, they describe why.
	Must be called within sharedAccess."

	restartsStopped ifFalse: [ failures add: anAssociation ]
]

{ #category : #'start-stop' }
GtRrWorkerManager >> addOrRemoveWorkers [
	"Add or remove workers to reach the current pool size.
	The watchdog starts the workers to add on its next pass, outside sharedAccess.
	Workers to remove are first those not started yet, then idle workers, stopped on purpose, see #removeWorkers:"

	remoteRunner
		critical: [ | poolSize currentSize |
			poolSize := self poolSize.
			currentSize := processes size + self startingCount + pendingStarts.
			poolSize > currentSize
				ifTrue: [ pendingStarts := pendingStarts + (poolSize - currentSize).
					self wakeWatchdog ].
			poolSize < currentSize
				ifTrue: [ | notStarted |
					notStarted := pendingStarts min: currentSize - poolSize.
					pendingStarts := pendingStarts - notStarted.
					currentSize - poolSize - notStarted > 0
						ifTrue: [ self removeWorkers: currentSize - poolSize - notStarted ] ] ]
]

{ #category : #private }
GtRrWorkerManager >> addStrictSymbolComparisonArgumentTo: aCollectionOfArguments [
	"Workers compare Strings and Symbols strictly when the runner does (GtRrWorker>>#enableStrictSymbolComparison).
	The request is an attribute: the image file of a worker may be older than the runner's code and not know a newer command line flag"

	(Symbol strictComparison
		and: [ (aCollectionOfArguments includes: GtRrWorker strictSymbolComparisonAttributeName) not ])
			ifTrue: [ aCollectionOfArguments
					add: '--attribute';
					add: GtRrWorker strictSymbolComparisonAttributeName;
					add: 'true' ]
]

{ #category : #accessing }
GtRrWorkerManager >> addVmArguments: aCollection [

	vmArguments addAll: aCollection
]

{ #category : #private }
GtRrWorkerManager >> announcePending [
	"Make the announcements decided within sharedAccess, in the order they were decided, see #defer:.
	Draining and making them is serialized by announcementMutex, so that concurrent callers keep the order. The lock order is announcementMutex, then sharedAccess (taken briefly to drain): called within sharedAccess, the announcements are left pending for the next call outside it. Called from an announcement being made, they are made by the outer call, after the current ones.
	The handlers run while announcementMutex is held: a handler that blocks (or waits for another announcement's handler) stalls the other callers, the watchdog included. This is accepted, handlers are expected to fork anything long or blocking, so it is rare.
	If the caller is terminated while it makes a drained batch, the rest of that batch is lost. This is accepted.
	An error in one announcement doesn't prevent the others, see #evaluateDeferred:.
	Must be called outside sharedAccess: announcement handlers may run any code, and the restarts stopped announcement reads the end of the last failed worker's log"

	(remoteRunner notNil and: [ remoteRunner sharedAccess isOwnerProcess ])
		ifTrue: [ ^ self ].
	announcementMutex isOwnerProcess ifTrue: [ ^ self ].
	announcementMutex
		critical: [ | pending |
			[ pending := self
					criticalIfRunner: [ | decided |
						decided := pendingAnnouncements.
						pendingAnnouncements := OrderedCollection new.
						decided ].
			pending notEmpty ]
				whileTrue: [ remoteRunner ifNotNil: [ pending do: [ :each | self evaluateDeferred: each ] ] ] ]
]

{ #category : #accessing }
GtRrWorkerManager >> autoRestart [
	^ autoRestart
]

{ #category : #accessing }
GtRrWorkerManager >> autoRestart: anObject [
	autoRestart := anObject
]

{ #category : #testing }
GtRrWorkerManager >> canReplaceStoppedWorkers [
	"Answer a boolean indicating whether the watchdog may replace workers that the runner stopped deliberately or assigned a task, even after the restart budget is exhausted"

	^ autoRestart and: [ state ~= #sessionIdChanged ]
]

{ #category : #testing }
GtRrWorkerManager >> canStartWorkers [
	"Answer a boolean indicating whether the watchdog may replace failed workers. Automatic restart must be available and the restart budget must have room"

	^ self canReplaceStoppedWorkers and: [ restartsStopped not ]
]

{ #category : #accessing }
GtRrWorkerManager >> changesFile [
	^changesFile
]

{ #category : #accessing }
GtRrWorkerManager >> changesFile: aString [

	changesFile := aString
]

{ #category : #accessing }
GtRrWorkerManager >> changesSync [
	^ changesSync
]

{ #category : #accessing }
GtRrWorkerManager >> changesSync: aBoolean [

	changesSync := aBoolean
]

{ #category : #private }
GtRrWorkerManager >> checkFailuresAt: aDateAndTime [
	"Stop restarting workers if too many failed within the failure window.
	Without automatic restart there is nothing to stop.
	The restarts stopped announcement is made outside sharedAccess, see #announcePending: only the index of the last failed worker is kept here, its log file (whose name may create a file, see #logPrefix) and the log's last error line are resolved then.
	Must be called within sharedAccess."

	| announcement lastIndex |
	restartsStopped ifTrue: [ ^ self ].
	failures
		removeAllSuchThat: [ :each | aDateAndTime - each key > self failureWindow ].
	(autoRestart and: [ failures size >= self maxFailures ]) ifFalse: [ ^ self ].
	restartsStopped := true.
	announcement := self newRestartsStoppedAnnouncement.
	lastIndex := self lastFailedWorkerIndex.
	self
		defer: [ lastIndex
				ifNotNil: [ :anIndex | announcement lastLogFile: (self logFileForIndex: anIndex) ].
			announcement lastErrorLine: (self lastErrorLineIn: announcement lastLogFile).
			remoteRunner announceAndLog: announcement.
			remoteRunner announceStatusMessageWithString: announcement reason ]
]

{ #category : #private }
GtRrWorkerManager >> cleanUp: aBlock [
	"Evaluate aBlock, a cleanup step such as terminating a worker process.
	An error (e.g. terminating a process whose handle went stale after the image was resumed) unwinds aBlock only, then is reported as a GtRrWorkerManagerCleanupErrorSignal, outside sharedAccess, see #emitCleanupError:, and the caller carries on. Cleanup often runs during unwinding, within sharedAccess, where no handler is active: an unhandled error would open a debugger while sharedAccess is owned. The handler returns normally, it never releases sharedAccess itself.
	May be called within or outside sharedAccess."

	| error |
	[ aBlock value ]
		on: Error
		do: [ :ex | 
			error := ex.
			ex return: nil ].
	error ifNotNil: [ self emitCleanupError: error ]
]

{ #category : #accessing }
GtRrWorkerManager >> commandLine [
	"Answer a string representing the command line that will be used to start the workers"

	^ String streamContents: [ :stream |
		stream
			<< settings serverExecutable fullName;
			space.
		(self newWorkerLocalProcessArgumentsFor: settings)
			do: [ :arg | stream << arg ]
			separatedBy: [ stream space ] ].
]

{ #category : #accessing }
GtRrWorkerManager >> connectionStrategyId [
	^ connectionStrategyId
]

{ #category : #accessing }
GtRrWorkerManager >> connectionStrategyId: anObject [
	connectionStrategyId := anObject
]

{ #category : #private }
GtRrWorkerManager >> criticalIfRunner: aBlock [
	"Evaluate aBlock within the sharedAccess of the receiver's runner.
	A worker manager that was never given a runner has nothing to share"

	^ remoteRunner
		ifNil: [ aBlock value ]
		ifNotNil: [ :aRemoteRunner | aRemoteRunner critical: aBlock ]
]

{ #category : #private }
GtRrWorkerManager >> defer: aBlock [
	"Evaluate aBlock at the next #announcePending, outside sharedAccess.
	Must be called within sharedAccess."

	pendingAnnouncements add: aBlock
]

{ #category : #private }
GtRrWorkerManager >> deferAnnouncement: anAnnouncement [
	"Announce anAnnouncement at the next #announcePending, outside sharedAccess.
	Must be called within sharedAccess."

	self defer: [ remoteRunner announceAndLog: anAnnouncement ]
]

{ #category : #private }
GtRrWorkerManager >> deferReplacementsOf: exitedProcesses by: replacedProcesses with: newProcesses [
	"Announce, at the next #announcePending, a GtRrWorkerReplacedAnnouncement for each of the exited processes.
	Each new process is paired with an exit in replacedProcesses, in order. The new process is nil for any exit without a replacement.
	With automatic restart all exits may be replaced while the restart budget permits, so when the pool shrinks a start may be credited to an exit stopped on purpose rather than to a failed exit of the same pass. The counts are right, this is accepted.
	Must be called within sharedAccess."

	| replacements |
	replacements := IdentityDictionary new.
	1
		to: (replacedProcesses size min: newProcesses size)
		do: [ :index | replacements at: (replacedProcesses at: index) put: (newProcesses at: index) ].
	exitedProcesses
		do: [ :each | 
			self
				deferAnnouncement: (GtRrWorkerReplacedAnnouncement new
						oldProcess: each;
						newProcess: (replacements at: each ifAbsent: [ nil ])) ]
]

{ #category : #private }
GtRrWorkerManager >> deferStatusMessage: aString [
	"Announce the status message aString at the next #announcePending, outside sharedAccess.
	Must be called within sharedAccess."

	self defer: [ remoteRunner announceStatusMessageWithString: aString ]
]

{ #category : #private }
GtRrWorkerManager >> emitCleanupError: anException [
	"Emit a GtRrWorkerManagerCleanupErrorSignal carrying anException.
	Loggers run synchronously and may do I/O or raise: within sharedAccess the signal is deferred to the next #announcePending, outside it, where an error while emitting is reported like that of any deferred announcement, see #evaluateDeferred:. Outside sharedAccess it is emitted directly, guarded, see #emitGuarded:.
	May be called within or outside sharedAccess."

	| signal |
	signal := GtRrWorkerManagerCleanupErrorSignal new
			exception: anException;
			yourself.
	(remoteRunner notNil and: [ remoteRunner sharedAccess isOwnerProcess ])
		ifTrue: [ self defer: [ signal emit ] ]
		ifFalse: [ self emitGuarded: signal ]
]

{ #category : #private }
GtRrWorkerManager >> emitGuarded: aSignal [
	"Emit aSignal, one of the receiver's error signals. Loggers run synchronously and may raise: an error while emitting is ignored, so that it can't escape the watchdog or a cleanup, e.g. leave announcementMutex owned by a dead watchdog.
	May be called within or outside sharedAccess, but within it only for signals that must not wait, see #emitCleanupError:."

	[ aSignal emit ] on: Error do: [ :ex | ex return: nil ]
]

{ #category : #private }
GtRrWorkerManager >> evaluateDeferred: aBlock [
	"Evaluate aBlock, a deferred announcement, see #announcePending.
	An error unwinds it, then is emitted as a signal, guarded against a failing logger (see #emitGuarded:), so that the other announcements are still made.
	Must be called outside sharedAccess."

	| error |
	[ aBlock value ]
		on: Error
		do: [ :ex | 
			error := ex.
			ex return: nil ].
	error
		ifNotNil: [ self
				emitGuarded: (GtRrWorkerManagerAnnouncementErrorSignal new
						exception: error;
						yourself) ]
]

{ #category : #private }
GtRrWorkerManager >> existingLogFileForIndex: aString [
	"Answer the stdout / stderr log file of the worker with the supplied index if it exists, or nil.
	Unlike #logFileForIndex: this creates nothing: #logPrefix creates a lock file and assigns the prefix the first time it is sent, before that no worker log was written, so there is nothing to find.
	A failure without an index (a worker that couldn't be started) has no log.
	Must be called outside sharedAccess: it checks the file system"

	| logFile |
	(aString isNil or: [ logPrefix isNil ]) ifTrue: [ ^ nil ].
	logFile := self logFileForIndex: aString.
	^ logFile exists ifTrue: [ logFile ] ifFalse: [ nil ]
]

{ #category : #accessing }
GtRrWorkerManager >> failureWindow [
	"Answer the duration after which a worker failure is forgotten, 10 minutes unless set, see #failureWindow:"

	^ failureWindow ifNil: [ 10 minutes ]
]

{ #category : #accessing }
GtRrWorkerManager >> failureWindow: aDurationOrNil [
	"Set the duration after which a worker failure is forgotten, nil for the default, see #failureWindow.
	A window shorter than the time between worker failures (e.g. the startup time of a worker image) means the restarts never stop: each failure is forgotten before the next one is noted.
	It applies from the next failure noted"

	failureWindow := aDurationOrNil
]

{ #category : #accessing }
GtRrWorkerManager >> failures [
	"Answer the recorded worker failures as time -> worker index associations. A failed spawn has a nil index.
	While restarts are enabled, old entries remain until another failure check prunes them. Once restarts stop, the failures are kept to explain the stop"

	^ failures
]

{ #category : #private }
GtRrWorkerManager >> failuresCountedIn: aCollection restartsStopped: aBoolean window: aDuration at: aDateAndTime [
	"Answer the failures of aCollection that count against the restart budget at aDateAndTime.
	While the restarts are not stopped, only the failures within the failure window count: the recorded failures are pruned during a failure check, see #checkFailuresAt:, which uses the same window test.
	Once the restarts are stopped the failures are frozen, they describe why, see #addFailure:, so they all count.
	Must be called outside sharedAccess, on a copy of the failures"

	aBoolean ifTrue: [ ^ aCollection ].
	^ aCollection reject: [ :each | aDateAndTime - each key > aDuration ]
]

{ #category : #private }
GtRrWorkerManager >> forgetWorkers [
	"Forget the failures and the workers of a previous start.
	Must be called within sharedAccess."

	restartsStopped
		ifTrue: [ self deferAnnouncement: GtRrWorkerRestartsResumedAnnouncement new ].
	failures removeAll.
	restartsStopped := false.
	stoppedWorkerIndices removeAll.
	taskedWorkerIndices removeAll.
	processIndices removeAll.
	pendingStarts := 0
]

{ #category : #private }
GtRrWorkerManager >> forkWatchdog [
	"Fork the watchdog process of the current run.
	It checks the workers when signaled, or every watchdog period (see #watchdogPeriod), until #watchdogContinuesFor: answers false.
	Must be called within sharedAccess."
	| run semaphore |
	run := watchdogRun.
	semaphore := watchdogSemaphore.
	watchdogActive := true.
	watchDog := GtRrProcessRegistry
				forkNamed: 'GtRrWorkerManager local watch dog'
				do: 
					[[self watchdogContinuesFor: run] whileTrue: 
							[semaphore waitTimeoutMilliseconds: self watchdogPeriod asMilliSeconds.
							self runWatchdogPassFor: run]]
]

{ #category : #ui }
GtRrWorkerManager >> gtCommandLineFor: aView [
	<gtView>

	^ aView text
		title: 'Command Line';
		priority: 20;
		text: [ self humanReadableCommandLine ]
]

{ #category : #ui }
GtRrWorkerManager >> gtFailuresFor: aView [
	"Show the worker failures that count against the restart budget, copied within sharedAccess, see #failuresCountedIn:restartsStopped:window:at:. While the restarts are not stopped, older failures are not shown, so that the list matches the count of #restartsAttributes.
	The items are pairs of a failure and its age, both computed with the same time per refresh, so that equal exit times show equal ages. The age is rounded to the nearest second and is never negative.
	A failure sends the log file of its worker if it already exists, see #existingLogFileForIndex:, otherwise the failure itself.
	The view updates on every runner announcement, see #gtRestartsFor:"

	<gtView>
	^ aView columnedList
		title: 'Failures';
		priority: 16;
		items: [ | stopped failuresCopy window now |
			self
				criticalIfRunner: [ stopped := restartsStopped.
					failuresCopy := failures copy.
					window := self failureWindow ].
			now := DateAndTime now.
			(self
				failuresCountedIn: failuresCopy
				restartsStopped: stopped
				window: window
				at: now)
				collect: [ :each | each -> ((now - each key max: Duration zero) roundTo: 1 second) ] ];
		column: 'Exit time' text: [ :each | each key key ];
		column: #Age text: [ :each | each value humanReadablePrintString ];
		column: 'Worker index' text: [ :each | each key value ifNil: [ '-' ] ];
		send: [ :each | (self existingLogFileForIndex: each key value) ifNil: [ each key ] ];
		updateWhen: GtRemoteRunnerAnnouncement
			in: [ remoteRunner ifNotNil: [ :aRemoteRunner | aRemoteRunner announcer ] ];
		actionUpdateButton
]

{ #category : #ui }
GtRrWorkerManager >> gtProcessesFor: aView [
	<gtView>

	^ aView list
		title: 'Processes';
		priority: 20;
		items: [ processes ];
		actionUpdateButton.
]

{ #category : #ui }
GtRrWorkerManager >> gtRestartsFor: aView [
	"Show the worker restart budget, see #restartsAttributes.
	The view updates on every runner announcement, as the runner summary does: a failed start announces only a status message, and the restarts stopped and resumed announcements are not worker announcements. A manager without a runner has no announcer, the view then updates through its update button only.
	The retry button is always shown: a Phlow button action has no enabled state and the toolbar isn't rebuilt when the items update. It reports the outcome, see #retryWorkerStartupFromView."

	<gtView>
	^ aView columnedList
		title: 'Restarts';
		priority: 15;
		items: [ self restartsAttributes ];
		column: #Attribute text: [ :item | item first ];
		column: #Value text: [ :item | item second ];
		send: [ :item | item third ];
		updateWhen: GtRemoteRunnerAnnouncement
			in: [ remoteRunner ifNotNil: [ :aRemoteRunner | aRemoteRunner announcer ] ];
		actionButtonIcon: BrGlamorousVectorIcons play
			tooltip: 'Retry worker startup'
			action: [ self inform: self retryWorkerStartupFromView ];
		actionUpdateButton
]

{ #category : #ui }
GtRrWorkerManager >> gtSummaryFor: aView [
	<gtView>

	^ aView columnedList
		  title: 'Summary';
		  priority: 10;
		  items: [ self summaryAttributes ];
		  column: #Attribute text: [ :item | item first ];
		  column: #Value text: [ :item | item second ];
		  send: [ :item | item last ];
		  actionUpdateButton
]

{ #category : #accessing }
GtRrWorkerManager >> humanReadableCommandLine [
	"Answer a string representing the command line that will be used to start the workers split over multiple lines.
	No attempt is made to provide shell line continuation."

	^ String streamContents: [ :stream |
		stream
			<< settings serverExecutable fullName.
		(self newWorkerLocalProcessArgumentsFor: settings) do: [ :arg | 
			(arg first = $-)
				ifTrue: [ stream cr; tab ]
				ifFalse: [ stream space ].
			stream << arg ] ].
]

{ #category : #initialize }
GtRrWorkerManager >> initialize [
	"Initialize the receiver"

	super initialize.
	workerIndex := 0.
	autoRestart := true.
	changesSync := true.
	"The LanguageLinkSettings are used to determine the executable, image and working directory"
	settings := LanguageLinkSettings pharoDefaultSettings.
	workerCountCalculator := GtRrWorkerCountCalculator new.
	processes := OrderedCollection new.
	watchdogSemaphore := Semaphore new.
	state := #notStarted.
	additionalArguments := OrderedCollection new.
	vmArguments := OrderedCollection new.
	failures := OrderedCollection new.
	restartsStopped := false.
	stoppedWorkerIndices := Set new.
	taskedWorkerIndices := Set new.
	processIndices := IdentityDictionary new.
	pendingStarts := 0.
	reservations := IdentitySet new.
	pendingAnnouncements := OrderedCollection new.
	announcementMutex := Monitor new.
	watchdogRun := 0.
	watchdogActive := false
]

{ #category : #testing }
GtRrWorkerManager >> isCurrentRun: aRun [
	"Answer a boolean indicating whether the receiver is running the watchdog run aRun, in the image session it was started in.
	Must be called within sharedAccess."

	^ state = #running
		and: [ watchdogRun = aRun
				and: [ currentSession = SessionManager default currentSession ] ]
]

{ #category : #testing }
GtRrWorkerManager >> isKnownWorkerIndex: aString [
	"Answer a boolean indicating whether aString is the index of one of the receiver's worker processes, or of a worker the current watchdog run is starting: such a worker may register, and be assigned a task or stopped, before its process is recorded. What the runner reports about it then applies once it is recorded, or is forgotten if it isn't, see #releaseReservation:.
	Must be called within sharedAccess."

	^ (processIndices includes: aString)
		or: [ reservations anySatisfy: [ :each | each includes: aString ] ]
]

{ #category : #private }
GtRrWorkerManager >> isReplacedOnExit: aProcess [
	"Answer a boolean indicating whether aProcess is eligible for replacement even after the restart budget is exhausted.
	Automatic restart must be available, and the runner must have stopped the worker deliberately or assigned it a task"

	| index |
	index := processIndices at: aProcess ifAbsent: [ ^ false ].
	^ self canReplaceStoppedWorkers
		and: [ (stoppedWorkerIndices includes: index)
				or: [ taskedWorkerIndices includes: index ] ]
]

{ #category : #testing }
GtRrWorkerManager >> isRunning [

	^ watchDog notNil and: [ state = #running ]
]

{ #category : #private }
GtRrWorkerManager >> lastErrorLineIn: aFileReferenceOrNil [
	"Answer the last error line (printed in red) of the supplied worker log, or nil.
	Only the end of the log is read, the log of a worker that ran for a long time can be large"

	| red reset contents |
	(aFileReferenceOrNil isNotNil and: [ aFileReferenceOrNil exists ]) ifFalse: [ ^ nil ].
	red := (String with: Character escape) , '[31m'.
	reset := (String with: Character escape) , '[0m'.
	contents := [ aFileReferenceOrNil binaryReadStreamDo: [ :stream | 
			stream position: (aFileReferenceOrNil size - self logTailSize max: 0).
			stream upToEnd asString ] ]
		on: FileException
		do: [ :ex | ^ nil ].
	contents lines reverseDo: [ :each | 
		(each includesSubstring: red) ifTrue: [ 
			^ ((each copyReplaceAll: red with: '') copyReplaceAll: reset with: '') trimBoth ] ].
	^ nil
]

{ #category : #private }
GtRrWorkerManager >> lastFailedWorkerIndex [
	"Answer the index of the last failed worker that has one (a worker that couldn't be started has none), or nil.
	Must be called within sharedAccess."

	^ failures reversed
		detect: [ :each | each value isNotNil ]
		ifFound: [ :each | each value ]
		ifNone: [ nil ]
]

{ #category : #private }
GtRrWorkerManager >> logFileForIndex: aString [
	"Answer the stdout / stderr log file of the worker with the supplied index"

	^ ('workerLogs/', self logPrefix, '.', aString, '.stdouterr.log') asFileReference
]

{ #category : #private }
GtRrWorkerManager >> logPrefix [
	"Answer the string to be used as a prefix for the worker logs"
	| logFile pid index lockFile |

	logPrefix ifNotNil: [ ^ logPrefix ].
	pid := GtOsSystemInfo current currentProcessId.
	index := 1.
	self class sharedAccess critical:
		[ [ logFile := String streamContents: [ :stream |
			stream
				<< 'worker.';
				print: pid;
				<< '.';
				print: index ].
		index := index + 1.
		lockFile := ('workerLogs/', logFile, '.lock') asFileReference.
		lockFile exists ] whileTrue.
		lockFile ensureCreateFile ].
	^ logPrefix := logFile.
]

{ #category : #private }
GtRrWorkerManager >> logTailSize [
	"Answer the number of bytes at the end of a worker log searched for its last error"

	^ 64 * 1024
]

{ #category : #accessing }
GtRrWorkerManager >> maxFailures [
	"Answer the number of workers that may fail within the failure window before restarts are stopped.
	Unless set (see #maxFailures:), half the pool, at least three workers. It is always at least 1: with 0 the restarts would stop on the first watchdog pass, before any worker exited"

	^ (maxFailures ifNil: [ self poolSize // 2 max: 3 ]) max: 1
]

{ #category : #accessing }
GtRrWorkerManager >> maxFailures: anIntegerOrNil [
	"Set the number of workers that may fail within the failure window before restarts are stopped, nil for the default that depends on the pool size, see #maxFailures.
	A value below 1 (zero or negative) is used as 1, otherwise the restarts would stop on the first watchdog pass, before any worker exited.
	It applies from the next failure noted"

	maxFailures := anIntegerOrNil
]

{ #category : #private }
GtRrWorkerManager >> missingWorkerCountReplacing: aNumberReplaceable [
	"Answer how many workers the watchdog should start to reach the pool size, counting the workers being started.
	Once the restarts are stopped, or without automatic restart, only the workers requested since the last pass (startup, pool growth) and, if allowed, the workers that just exited and are replaceable (stopped on purpose by the runner, or assigned a task) are started, otherwise the pool would drain, see #noteExitedProcesses:at:.
	Must be called within sharedAccess."

	| missing |
	missing := self poolSize - processes size - self startingCount max: 0.
	self canStartWorkers ifTrue: [ ^ missing ].
	^ missing
		min: pendingStarts
				+ (self canReplaceStoppedWorkers ifTrue: [ aNumberReplaceable ] ifFalse: [ 0 ])
]

{ #category : #private }
GtRrWorkerManager >> newRestartsStoppedAnnouncement [
	"Answer the announcement describing why the restarts were stopped.
	The log of the last failed worker and its last error line are resolved outside sharedAccess, see #checkFailuresAt:.
	Must be called within sharedAccess."

	^ GtRrWorkerRestartsStoppedAnnouncement new
		reason: self restartsStoppedDescription;
		failures: failures asArray;
		poolSize: self poolSize;
		runningWorkerCount: (processes select: #isRunning) size
]

{ #category : #private }
GtRrWorkerManager >> newWorkerLocalProcessArgumentsFor: someSettings [
	"Answer the command line arguments for the most recently reserved worker index, see #newWorkerLocalProcessArgumentsFor:index:"

	^ self
		newWorkerLocalProcessArgumentsFor: someSettings
		index: workerIndex asString
]

{ #category : #private }
GtRrWorkerManager >> newWorkerLocalProcessArgumentsFor: someSettings index: aString [
	"Answer the command line arguments of the local worker with the supplied index"

	| args logDir |
	remoteIpAddress
		ifNil: [ self error: 'Attempt to start worker without server address' ].

	logDir := 'workerLogs'.
	args := OrderedCollection new.
	args addAll: vmArguments.
	args
		add: someSettings serverImage fullName;
		add: 'clap';
		add: 'remoteRunnerWorker'.
	workerClassName
		ifNotNil: [ args
				add: '--workerClass';
				add: workerClassName ].
	args
		add: '--log';
		add: '--logDir';
		add: logDir;
		add: '--logPrefix';
		add: self logPrefix , '.' , aString;
		add: '--serverSocketAddress';
		add: remoteIpAddress asString.
	connectionStrategyId
		ifNotNil: [ args
				add: '--connectionStrategy';
				add: connectionStrategyId asString ].
	changesSync ifTrue: [ args add: '--changesSync' ].
	changesFile
		ifNotNil: [ args
				add: '--changesFile';
				add: changesFile ].
	args addAll: additionalArguments.
	args
		add: '--attribute';
		add: 'workerStdouterrLog';
		add: (self logFileForIndex: aString) fullName.
	self addStrictSymbolComparisonArgumentTo: args.
	args
		add: '--attribute';
		add: 'gtRrWorkerIndex';
		add: aString.
	args
		add: '--detachChangesDir';
		add: logDir;
		add: '--epiceaMemoryStore';
		add: '--noLepiterReload';
		add: '--noGtImageUpdate'.
	^ args
]

{ #category : #private }
GtRrWorkerManager >> newWorkerLocalProcessIndex: aString [
	"Spawn the local worker image with the supplied index and answer its process.
	From the moment spawn answers until the process is answered, it is terminated if this is curtailed (termination, or an error, e.g. while subscribing it to the image shutdown): the caller never sees it, nothing else would stop it.
	A termination inside spawn itself, once the OS process has started, can still leave it running: that is library code, this is accepted.
	Must be called outside sharedAccess."

	| builder process logFile |
	'workerLogs' asFileReference ensureCreateDirectory.
	logFile := self logFileForIndex: aString.
	builder := GtExternalProcessBuilder new
			command: settings serverExecutable fullName;
			args: (self newWorkerLocalProcessArgumentsFor: settings index: aString);
			fileStdout: logFile;
			fileStderr: logFile;
			workingDirectory: settings workingDirectory resolve fullName.
	process := builder createNativeCommand spawn.
	[ process terminateOnShutdown ]
		ifCurtailed: [ self cleanUp: [ process terminate ] ].
	^ process
]

{ #category : #private }
GtRrWorkerManager >> newWorkerProcessIndex: aString [
	"Create the worker process with the supplied index and answer it, see #processFactory:.
	Must be called outside sharedAccess."

	^ processFactory
		ifNil: [ self newWorkerLocalProcessIndex: aString ]
		ifNotNil: [ :aBlock | aBlock value: aString ]
]

{ #category : #'api - worker' }
GtRrWorkerManager >> noWorkersExpectedReason [
	"Answer a description of why no worker will be able to run a job, or nil if a worker is registered, its process is still running, or a worker is being or may still be started.
	While the receiver isn't running (never started, or stopped) it starts no workers, but a worker may still register on its own (in-image, or connected manually), so answer nil.
	Must be called within sharedAccess."

	remoteRunner registeredWorkers ifNotEmpty: [ ^ nil ].
	state = #sessionIdChanged
		ifTrue: [ ^ 'No worker can run this job: the image session changed, workers are not restarted' ].
	state = #running ifFalse: [ ^ nil ].
	(self canStartWorkers
		or: [ self startingCount + pendingStarts > 0
				or: [ processes
						anySatisfy: [ :each | each isRunning or: [ self isReplacedOnExit: each ] ] ] ])
		ifTrue: [ ^ nil ].
	^ 'No worker can run this job: '
		, (restartsStopped
				ifTrue: [ self restartsStoppedDescription ]
				ifFalse: [ 'all workers exited and automatic restart is disabled' ])
]

{ #category : #private }
GtRrWorkerManager >> noteExitedProcesses: aCollection at: aDateAndTime [
	"Classify the exited processes:
	- stopped by the runner on purpose: replaced;
	- assigned a task: replaced, not a failure, the task retry strategy handles a worker that exits while running a task;
	- otherwise, i.e. exited on its own before its first task assignment: a failure, see #checkFailuresAt:.
	Answer the processes to replace.
	Must be called within sharedAccess."

	| replaceable |
	replaceable := OrderedCollection new.
	aCollection
		do: [ :each | 
			| index |
			index := processIndices removeKey: each ifAbsent: [ nil ].
			((stoppedWorkerIndices includes: index)
				or: [ taskedWorkerIndices includes: index ])
				ifTrue: [ stoppedWorkerIndices remove: index ifAbsent: [  ].
					taskedWorkerIndices remove: index ifAbsent: [  ].
					replaceable add: each ]
				ifFalse: [ self addFailure: aDateAndTime -> index ] ].
	self checkFailuresAt: aDateAndTime.
	^ replaceable
]

{ #category : #private }
GtRrWorkerManager >> noteFailedStart: anError [
	"Count a worker that couldn't be started as a failure.
	Must be called within sharedAccess."

	| now |
	now := DateAndTime now.
	self addFailure: now -> nil.
	self
		deferStatusMessage: 'Failed to start a worker: ' , anError messageText asString.
	self checkFailuresAt: now
]

{ #category : #accessing }
GtRrWorkerManager >> pharoDebugLog [
	"Temporary backward compatibility.
	Answer the PharoDebug.log filename that is generated by the worker."

	^ self logPrefix, '.', workerIndex asString, '.PharoDebug.log'
]

{ #category : #accessing }
GtRrWorkerManager >> pharoDebugLog: aString [
	"The PharoDebug.log file is now controlled via `--logPrefix`"
]

{ #category : #accessing }
GtRrWorkerManager >> poolSize [

	^ workerCountCalculator workerCount
]

{ #category : #accessing }
GtRrWorkerManager >> poolSize: anInteger [
	"Set the receiver's pool size to the fixed value provided.
	If the runner has been started, add new workers or disconnect existing workers as required."
	| oldSize |

	oldSize := self poolSize.
	workerCountCalculator := GtRrWorkerCountCalculator fixedCount: anInteger.
	oldSize = self poolSize ifTrue: [ ^ self ].
	(remoteRunner isNotNil and: [ remoteRunner isRunning ]) ifTrue:
		[ remoteRunner critical:
			[ self addOrRemoveWorkers ] ]
]

{ #category : #accessing }
GtRrWorkerManager >> processCount [

	^ processes size.
]

{ #category : #accessing }
GtRrWorkerManager >> processFactory [
	"Answer the block that creates a worker process from its index (a String), or nil to spawn a local worker image, see #newWorkerProcessIndex:"

	^ processFactory
]

{ #category : #accessing }
GtRrWorkerManager >> processFactory: aBlockOrNil [
	"Set the block that creates a worker process from its index (a String) instead of spawning a local worker image.
	The examples use it to stand in example processes for the worker processes"

	processFactory := aBlockOrNil
]

{ #category : #accessing }
GtRrWorkerManager >> processes [

	^ processes
]

{ #category : #private }
GtRrWorkerManager >> recordProcess: aProcess index: aString [
	"Remember the worker index of the supplied process, it identifies the worker when it registers or is stopped"

	processIndices at: aProcess put: aString
]

{ #category : #private }
GtRrWorkerManager >> recordStartedProcess: aProcess index: aString reservation: aReservation run: aRun [
	"Record the worker process just started outside sharedAccess for the index aString of aReservation, and answer true.
	It is recorded as soon as it is started, so that the runner's messages about the worker (assigned a task, stopped) are not lost, see #workerAssignedTask: and #workerStopped:. Those received while it was being started apply to it, they are kept by index.
	The index is recorded first and removed from aReservation last, so that a termination between the steps can't leave a process in processes without its index.
	If the receiver no longer runs the watchdog run aRun (shut down, started again, or the image session changed), terminate it instead (an error doing so is handled, see #cleanUp:) and answer false: nothing else would stop it, and the remaining workers of aReservation must not be started.
	Must be called within sharedAccess."

	(self isCurrentRun: aRun)
		ifFalse: [ self cleanUp: [ aProcess terminate ].
			^ false ].
	self recordProcess: aProcess index: aString.
	processes add: aProcess.
	aReservation remove: aString ifAbsent: [  ].
	^ true
]

{ #category : #'api - worker' }
GtRrWorkerManager >> registerWorker: aWorkerConnection [
	"Do nothing"
]

{ #category : #private }
GtRrWorkerManager >> releaseReservation: aReservation [
	"Stop counting the indices of aReservation that were not recorded as starting, and forget what the runner reported about them (assigned a task, stopped on purpose): they will never be recorded, see #isKnownWorkerIndex:.
	An index that was recorded but not yet removed from aReservation (the watchdog was terminated in between, see #recordStartedProcess:index:reservation:run:) belongs to a live worker: its marks are kept.
	Releasing a reservation twice, or a reservation of a previous run (no longer counted, see #startWatchdog), changes nothing more.
	Must be called within sharedAccess."

	aReservation
		do: [ :each | 
			(processIndices includes: each)
				ifFalse: [ taskedWorkerIndices remove: each ifAbsent: [  ].
					stoppedWorkerIndices remove: each ifAbsent: [  ] ] ].
	reservations remove: aReservation ifAbsent: [  ]
]

{ #category : #accessing }
GtRrWorkerManager >> remoteIpAddress [
	^ remoteIpAddress
]

{ #category : #accessing }
GtRrWorkerManager >> remoteIpAddress: anObject [
	remoteIpAddress := anObject
]

{ #category : #accessing }
GtRrWorkerManager >> remoteRunner [
	^ remoteRunner
]

{ #category : #accessing }
GtRrWorkerManager >> remoteRunner: anObject [
	remoteRunner := anObject
]

{ #category : #private }
GtRrWorkerManager >> removeExitedProcesses [
	"Remove the processes that exited, without counting them as failures.
	Must be called within sharedAccess."

	| exited |
	exited := processes reject: #isRunning.
	processes removeAll: exited.
	exited
		do: [ :each | 
			(processIndices removeKey: each ifAbsent: [ nil ])
				ifNotNil: [ :index | 
					stoppedWorkerIndices remove: index ifAbsent: [  ].
					taskedWorkerIndices remove: index ifAbsent: [  ] ] ]
]

{ #category : #private }
GtRrWorkerManager >> removeWorkers: anInteger [
	"Remove the specified number of workers from the pool.
	Only remove workers that are currently available, i.e. idle.
	This is a best attempt, not a guarantee, if the workers are all currently busy this will quietly return.
	Must be called within sharedAccess."
	| removeCount workers |

	remoteRunner sharedAccess assertIsOwner.
	removeCount := anInteger min: remoteRunner availableWorkers size.
	workers := remoteRunner availableWorkers asArray first: removeCount.
	workers do: [ :worker | worker connection stop ].
]

{ #category : #private }
GtRrWorkerManager >> reserveWorkerIndices: anInteger in: aReservation [
	"Add anInteger new worker indices (Strings) to aReservation, an empty OrderedCollection, for the workers that the current watchdog run is about to start, see #startWorkersReserved:run:.
	Its indices count as starting (see #startingCount) until they are recorded, see #recordStartedProcess:index:reservation:run:, or the reservation is released, see #releaseReservation:. The caller creates aReservation beforehand, so that it can release it however its pass ends.
	Must be called within sharedAccess."

	anInteger
		timesRepeat: [ aReservation add: (workerIndex := workerIndex + 1) asString ].
	reservations add: aReservation
]

{ #category : #ui }
GtRrWorkerManager >> restartsAttributes [
	"Answer the worker restart budget of the receiver as { label. display value. object to send } triples.
	The state is copied once within sharedAccess, the rows are built from the copy outside it. The failure limit is computed and the indices are sorted outside too: the pool size may query the operating system.
	The failures are those that count against the budget now, see #failuresCountedIn:restartsStopped:window:at:.
	The last failed worker sends its log file only if it already exists, see #existingLogFileForIndex:, otherwise the failures"

	| stopped automatic failuresCopy window tasked stoppedIndices starting pending lastIndex limit counted |
	self criticalIfRunner: [
		stopped := restartsStopped.
		automatic := autoRestart.
		failuresCopy := failures copy.
		window := self failureWindow.
		tasked := taskedWorkerIndices asArray.
		stoppedIndices := stoppedWorkerIndices asArray.
		starting := self startingCount.
		pending := pendingStarts.
		lastIndex := self lastFailedWorkerIndex ].
	limit := self maxFailures.
	tasked := self sortedIndices: tasked.
	stoppedIndices := self sortedIndices: stoppedIndices.
	counted := self
		failuresCountedIn: failuresCopy
		restartsStopped: stopped
		window: window
		at: DateAndTime now.
	^ {
		{ 'Restarts stopped'. stopped. self }.
		{ 'Auto restart'. automatic. self }.
		{ 'Failures'.
			'{1} / {2} within {3}' format: { counted size. limit. window humanReadablePrintString }.
			counted }.
		{ 'Max failures'. limit. self }.
		{ 'Failure window'. window humanReadablePrintString. window }.
		{ 'Tasked workers'. (', ' join: tasked) ifEmpty: [ '-' ]. tasked }.
		{ 'Stopped workers'. (', ' join: stoppedIndices) ifEmpty: [ '-' ]. stoppedIndices }.
		{ 'Starting'. starting. self }.
		{ 'Pending starts'. pending. self }.
		{ 'Last failed worker'.
			lastIndex ifNil: [ '-' ].
			(self existingLogFileForIndex: lastIndex) ifNil: [ failuresCopy ] } }
]

{ #category : #testing }
GtRrWorkerManager >> restartsStopped [

	^ restartsStopped
]

{ #category : #private }
GtRrWorkerManager >> restartsStoppedDescription [
	"Answer a description of why the worker restarts were stopped"

	^ String
		streamContents: [ :stream | 
			stream
				<< 'worker restarts were stopped after ';
				print: failures size;
				<< ' workers exited on their own within ';
				<< self failureWindow humanReadablePrintString;
				<< ', before running a task' ]
]

{ #category : #'start-stop' }
GtRrWorkerManager >> retryWorkerStartup [
	"If the receiver is running and restarts have stopped, clear the recorded failures, reset the restart stop flag, announce that restarts have resumed, and wake the watchdog.
	Automatic restart must still be enabled to replace failed workers"

	remoteRunner
		critical: [ (restartsStopped and: [ self isRunning ])
				ifTrue: [ self removeExitedProcesses.
					failures removeAll.
					restartsStopped := false.
					self deferAnnouncement: GtRrWorkerRestartsResumedAnnouncement new.
					self wakeWatchdog ] ].
	self announcePending
]

{ #category : #ui }
GtRrWorkerManager >> retryWorkerStartupFromView [
	"Retry the worker startup for the retry button of #gtRestartsFor:, and answer a description of what happened.
	Like #retryWorkerStartup, do nothing unless there is a runner, the receiver is running and its restarts are stopped.
	These checks are made outside sharedAccess, #retryWorkerStartup makes them again within it: after a concurrent change the answer may say that the startup was retried when it wasn't. Only the message is affected, this is accepted"

	remoteRunner ifNil: [ ^ 'No remote runner' ].
	self isRunning ifFalse: [ ^ 'The worker manager is not running' ].
	self restartsStopped ifFalse: [ ^ 'Worker restarts are not stopped' ].
	self retryWorkerStartup.
	^ 'Worker startup retried'
]

{ #category : #private }
GtRrWorkerManager >> runWatchdogPassFor: aRun [
	"Run a watchdog pass of the run aRun, unless a newer run started, see #watchDogCheckFor:.
	An error unwinds the pass, which releases sharedAccess, and is emitted as a signal once released, guarded against a failing logger (see #emitGuarded:). The watchdog carries on with its next pass. The workers replaced by a pass cut short by an error are not announced, but anything the pass deferred before the error is, outside sharedAccess"

	| error |
	watchdogRun = aRun ifFalse: [ ^ self ].
	[ self watchDogCheckFor: aRun ]
		on: Error
		do: [ :ex | 
			error := ex.
			ex return: nil ].
	error
		ifNotNil: [ self
				emitGuarded: (GtRrWorkerManagerWatchdogErrorSignal new
						exception: error;
						yourself).
			self announcePending ]
]

{ #category : #accessing }
GtRrWorkerManager >> settings [
	^settings
]

{ #category : #'start-stop' }
GtRrWorkerManager >> shutdown [

	self shutdownLocalWorkers.
]

{ #category : #'start-stop' }
GtRrWorkerManager >> shutdownLocalWorkers [
	"Stop the watchdog and terminate the worker processes.
	Within sharedAccess, so that the watchdog can't record workers that would be left running.
	The watchdog finishes its current pass before exiting. It discards any processes started after the run stopped, see #recordStartedProcess:index:reservation:run:.
	Never terminate the watchdog from a process that owns sharedAccess: the terminating process waits for the watchdog's unwind blocks, which need sharedAccess, so it would deadlock"

	self
		criticalIfRunner: [ state := #stopped.
			watchDog := nil.
			processes do: #terminate.
			processes removeAll.
			processIndices removeAll.
			stoppedWorkerIndices removeAll.
			taskedWorkerIndices removeAll.
			pendingStarts := 0 ].
	"Let a waiting watchdog end now"
	self signalWatchdog
]

{ #category : #'start-stop' }
GtRrWorkerManager >> signalWatchdog [
	"Signal the watchdog to check immediately"

	watchdogSemaphore signal.
]

{ #category : #private }
GtRrWorkerManager >> sortedIndices: aCollection [
	"Answer the supplied worker indices sorted by length, then alphabetically, so that numeric indices are in numeric order"

	^ aCollection asArray
		sort: [ :a :b | a size < b size or: [ a size = b size and: [ a <= b ] ] ]
]

{ #category : #'start-stop' }
GtRrWorkerManager >> startLocalWorkers [
	"Start the watchdog. Its first pass starts the workers up to the pool size, see #watchDogCheck"

	| poolSize |
	self
		criticalIfRunner: [ workerCountCalculator reset.
			self forgetWorkers.
			poolSize := self poolSize.
			pendingStarts := poolSize.
			self startWatchdog ].
	poolSize > 0 ifTrue: [ self signalWatchdog ].
	self announcePending
]

{ #category : #'start-stop' }
GtRrWorkerManager >> startLocalWorkersFor: aGtRrJobContext [

	self startLocalWorkers.
]

{ #category : #private }
GtRrWorkerManager >> startWatchdog [
	"Start a new run of the watchdog, the only process that starts workers while the receiver is running, see #watchDogCheckFor:.
	The watchdog of a previous run ends on its own, terminating the workers it still starts. Its reservations no longer count, see #startingCount.
	Must be called within sharedAccess."

	state := #running.
	currentSession := SessionManager default currentSession.
	watchdogRun := watchdogRun + 1.
	reservations := IdentitySet new.
	watchdogSemaphore := Semaphore new.
	self forkWatchdog
]

{ #category : #private }
GtRrWorkerManager >> startWorkersReserved: aReservation run: aRun [
	"Start a worker process for each index of aReservation, recording each as soon as it is started, see #recordStartedProcess:index:reservation:run:.
	Answer the recorded processes -> the error of the worker that couldn't be started, or nil.
	Stop at the first worker that can't be started: it counts as one failure, and a later watchdog pass tries again. Its error is emitted as a signal, guarded against a failing logger, see #emitGuarded:. Stop as well once the receiver no longer runs the watchdog run aRun: this is checked before each start too, e.g. a shutdown during the wait on Windows starts no further worker.
	If this is curtailed (error or termination), a process started but not recorded is terminated. The caller releases aReservation.
	Must be called outside sharedAccess: starting a process takes time, and on Windows each worker gets a second before the next one starts"

	| isWindows indices recorded error process position |
	isWindows := OSPlatform current isWindows.
	indices := aReservation copy.
	recorded := OrderedCollection new.
	position := 0.
	[ [ position < indices size and: [ error isNil ] ]
		whileTrue: [ | index |
			position := position + 1.
			index := indices at: position.
			"Pharo writes a number of files during startup.
			Windows locks these files causing the workers to fail during startup,
			give each worker a fighting chance to get going."
			(isWindows and: [ position > 1 ]) ifTrue: [ 1 second wait ].
			(self criticalIfRunner: [ self isCurrentRun: aRun ])
				ifFalse: [ position := indices size ]
				ifTrue: [ process := nil.
					process := [ self newWorkerProcessIndex: index ]
							on: Error
							do: [ :ex | 
								error := ex.
								ex return: nil ].
					process
						ifNotNil: [ (self
								criticalIfRunner: [ self
										recordStartedProcess: process
										index: index
										reservation: aReservation
										run: aRun ])
								ifTrue: [ recorded add: process ]
								ifFalse: [ position := indices size ].
							process := nil ] ] ] ]
		ifCurtailed: [ process ifNotNil: [ :aProcess | self terminateUnlessRecorded: aProcess ] ].
	error
		ifNotNil: [ self
				emitGuarded: (GtRrWorkerStartErrorSignal new
						exception: error;
						yourself) ].
	^ recorded -> error
]

{ #category : #accessing }
GtRrWorkerManager >> startingCount [
	"Answer the number of workers that the current watchdog run reserved and hasn't recorded yet, see #reserveWorkerIndices:in:.
	The reservations of a previous run are not counted: that run terminates the workers it still starts, see #recordStartedProcess:index:reservation:run:.
	Must be called within sharedAccess."

	^ reservations inject: 0 into: [ :sum :each | sum + each size ]
]

{ #category : #'start-stop' }
GtRrWorkerManager >> startup [

	self startLocalWorkers.
]

{ #category : #accessing }
GtRrWorkerManager >> state [

	^ state
]

{ #category : #accessing }
GtRrWorkerManager >> stoppedWorkerIndices [
	"Answer a copy of the indices of the workers that the runner stopped on purpose, see #workerStopped:.
	Must be called within sharedAccess."

	^ stoppedWorkerIndices copy
]

{ #category : #ui }
GtRrWorkerManager >> summaryAttributes [
	"Answer the summary rows of the receiver.
	The restart state is copied within sharedAccess, the failure limit is computed outside it, see #restartsAttributes for the details"

	| stopped failuresCopy window counted |
	self criticalIfRunner: [
		stopped := restartsStopped.
		failuresCopy := failures copy.
		window := self failureWindow ].
	counted := self
		failuresCountedIn: failuresCopy
		restartsStopped: stopped
		window: window
		at: DateAndTime now.
	^ OrderedCollection new
		add: { #Running. self isRunning. self. };
		add: { #ProcessCount. self processCount. processes. };
		add: { 'Restarts stopped'. stopped. self. };
		add: { 'Failures'. '{1} / {2}' format: { counted size. self maxFailures }. counted. };
		yourself
]

{ #category : #accessing }
GtRrWorkerManager >> taskedWorkerIndices [
	"Answer a copy of the indices of the workers that were assigned a task, see #workerAssignedTask:.
	Must be called within sharedAccess."

	^ taskedWorkerIndices copy
]

{ #category : #private }
GtRrWorkerManager >> terminateUnlessRecorded: aProcess [
	"Terminate aProcess, a worker process started by a watchdog pass that was curtailed (error or termination), unless it was recorded: nothing else would stop it.
	The decision is taken within sharedAccess: if the pass was curtailed after its index was recorded but before it was added to processes, the index is forgotten too, so that it doesn't stay known, see #isKnownWorkerIndex:. Only the unwinding watchdog could record aProcess, so it can't be recorded meanwhile.
	The process is terminated outside sharedAccess, an error doing so is handled and reported directly, see #cleanUp:.
	Must be called outside sharedAccess."

	| recorded |
	recorded := self
			criticalIfRunner: [ (processes identityIncludes: aProcess)
					or: [ processIndices removeKey: aProcess ifAbsent: [  ].
						false ] ].
	recorded
		ifFalse: [ self cleanUp: [ aProcess isRunning ifTrue: [ aProcess terminate ] ] ]
]

{ #category : #private }
GtRrWorkerManager >> wakeWatchdog [
	"Let the watchdog check the workers now.
	Fork it again if it ended, e.g. without automatic restart it ends once no worker process is left, or if it was terminated or is being terminated: a watchdog being terminated is only terminated once its unwind blocks, which need sharedAccess, have run.
	This is the only place a terminated watchdog is replaced (pool growth, #retryWorkerStartup): #signalWatchdog doesn't fork one.
	Must be called within sharedAccess."

	state = #running ifFalse: [ ^ self ].
	(watchdogActive not
		or: [ watchDog isNil or: [ watchDog isTerminated or: [ watchDog isTerminating ] ] ])
		ifTrue: [ self forkWatchdog ].
	self signalWatchdog
]

{ #category : #private }
GtRrWorkerManager >> watchDogCheck [
	"Run a watchdog pass for the current run, see #watchDogCheckFor:"

	self watchDogCheckFor: watchdogRun
]

{ #category : #private }
GtRrWorkerManager >> watchDogCheckFor: aRun [
	"Check for workers that exited, then start the missing workers up to the pool size if appropriate, see #missingWorkerCountReplacing:.
	Workers that exit on their own before their first task assignment are failures, see #noteExitedProcesses:at:.
	sharedAccess is held only to decide and record: the worker processes are started, the worker logs read and the announcements made outside it.
	The pass belongs to the watchdog run aRun: it does nothing if, once within sharedAccess, the receiver no longer runs aRun (e.g. it was shut down while the pass waited for sharedAccess), and stops starting workers as soon as that happens, see #startWorkersReserved:run:. A session change is noted within sharedAccess, and only while aRun is still the current run, so that it can't overwrite a concurrent restart. Then, outside sharedAccess, the jobs that no worker can run are canceled with the session changed reason, see #noWorkersExpectedReason.
	The reservation is created before it is filled within sharedAccess, so that however the pass ends (error or termination, even right after sharedAccess is released) the workers it reserved and didn't record stop counting as starting, see #releaseReservation:. The release runs once the unwinding has released sharedAccess, see #cleanUp:.
	A pass cut short by an error doesn't announce the workers it replaced, see #runWatchdogPassFor:"

	| exited replacing reservation outcome decided |
	state = #running ifFalse: [ ^ self ].
	"Terminate if the session has changed to prevent the possibility of accidentally starting workers because the image was saved in an inconsistent state."
	currentSession = SessionManager default currentSession
		ifFalse: [ self
				criticalIfRunner: [ (state = #running and: [ watchdogRun = aRun ])
						ifTrue: [ state := #sessionIdChanged ] ].
			remoteRunner
				ifNotNil: [ :aRemoteRunner | aRemoteRunner terminateJobsOnNoWorkers ].
			^ self ].
	reservation := OrderedCollection new.
	decided := false.
	[
		"Decide which workers to replace and how many to start"
		self criticalIfRunner: [ (self isCurrentRun: aRun)
				ifTrue: [ | replaceable |
					exited := processes reject: #isRunning.
					processes removeAll: exited.
					replaceable := self noteExitedProcesses: exited at: DateAndTime now.
					replacing := self canStartWorkers
							ifTrue: [ exited ]
							ifFalse: [ self canReplaceStoppedWorkers ifTrue: [ replaceable ] ifFalse: [ #() ] ].
					self
						reserveWorkerIndices: (self missingWorkerCountReplacing: replaceable size)
						in: reservation.
					pendingStarts := 0.
					decided := true ] ].
	decided
		ifTrue: [
			"Start the workers and record each as soon as it starts"
			outcome := self
				startWorkersReserved: reservation
				run: aRun.
			"Note the outcome"
			self
				criticalIfRunner: [ self releaseReservation: reservation.
					(outcome value notNil and: [ self isCurrentRun: aRun ])
						ifTrue: [ self noteFailedStart: outcome value ].
					self
						deferReplacementsOf: exited
						by: replacing
						with: outcome key ] ] ]
		ifCurtailed: [ self
				criticalIfRunner: [ self cleanUp: [ self releaseReservation: reservation ] ] ].
	decided ifFalse: [ ^ self ].
	self announcePending.
	remoteRunner
		ifNotNil: [ :aRemoteRunner | aRemoteRunner terminateJobsOnNoWorkers ]
]

{ #category : #private }
GtRrWorkerManager >> watchdogContinuesFor: aRun [
	"Answer a boolean indicating whether the watchdog of the supplied run carries on: the receiver is running that run, and workers may still have to be started or replaced.
	Decided within sharedAccess, so that #wakeWatchdog knows when it has to fork a new watchdog"

	^ self
		criticalIfRunner: [ (watchdogRun = aRun
				and: [ state = #running
						and: [ autoRestart or: [ processes notEmpty or: [ pendingStarts > 0 ] ] ] ])
				or: [ watchdogRun = aRun ifTrue: [ watchdogActive := false ].
					false ] ]
]

{ #category : #accessing }
GtRrWorkerManager >> watchdogPeriod [
	"Answer the longest time the watchdog waits between two passes when it isn't signaled, 30 seconds unless set, see #watchdogPeriod:.
	It is at least 10 milliseconds: a shorter wait would return at once and the watchdog would busy-loop, taking sharedAccess every pass"

	^ (watchdogPeriod ifNil: [ 30 seconds ]) max: 10 milliSeconds
]

{ #category : #accessing }
GtRrWorkerManager >> watchdogPeriod: aDurationOrNil [
	"Set the longest time the watchdog waits between two passes when it isn't signaled, nil for the default, see #watchdogPeriod.
	A period shorter than 10 milliseconds (including zero or negative) is used as 10 milliseconds, so that the watchdog can't busy-loop.
	A running watchdog uses it from its next wait"

	watchdogPeriod := aDurationOrNil
]

{ #category : #'api - worker' }
GtRrWorkerManager >> workerAssignedTask: aWorkerConnection [
	"The runner assigned a task to the supplied worker.
	From now on its exit is not a failure: a worker that exits while running a task (e.g. a test that crashes the VM) is handled by the task retry strategy, and the watchdog replaces it, see #noteExitedProcesses:at:.
	A worker whose process is still being started counts too, see #isKnownWorkerIndex:.
	Must be called within sharedAccess."

	aWorkerConnection attributes
		at: #gtRrWorkerIndex
		ifPresent: [ :index | (self isKnownWorkerIndex: index) ifTrue: [ taskedWorkerIndices add: index ] ]
]

{ #category : #accessing }
GtRrWorkerManager >> workerClassName [
	^ workerClassName
]

{ #category : #accessing }
GtRrWorkerManager >> workerClassName: anObject [
	workerClassName := anObject
]

{ #category : #accessing }
GtRrWorkerManager >> workerCountCalculator [
	^ workerCountCalculator
]

{ #category : #accessing }
GtRrWorkerManager >> workerCountCalculator: anObject [
	workerCountCalculator := anObject
]

{ #category : #'api - worker' }
GtRrWorkerManager >> workerStopped: aWorkerConnection [
	"The runner is stopping the supplied worker on purpose (job terminated, pool reduced, heartbeat lost, runner stopped).
	Its exit is not a failure.
	A worker whose process is still being started counts too, see #isKnownWorkerIndex:"

	aWorkerConnection attributes
		at: #gtRrWorkerIndex
		ifPresent: [ :index | 
			remoteRunner
				critical: [ (self isKnownWorkerIndex: index) ifTrue: [ stoppedWorkerIndices add: index ] ] ]
]
