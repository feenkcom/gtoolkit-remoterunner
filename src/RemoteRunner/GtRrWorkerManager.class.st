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
		'startingCount',
		'pendingAnnouncements',
		'watchdogRun',
		'watchdogActive'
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
			currentSize := processes size + startingCount + pendingStarts.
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

{ #category : #accessing }
GtRrWorkerManager >> addVmArguments: aCollection [

	vmArguments addAll: aCollection
]

{ #category : #private }
GtRrWorkerManager >> announcePending [
	"Make the announcements decided within sharedAccess, in the order they were decided.
	Must be called outside sharedAccess: announcement handlers may run any code, and the restarts stopped announcement reads the end of the last failed worker's log"

	| pending |
	pending := self
			criticalIfRunner: [ | decided |
				decided := pendingAnnouncements.
				pendingAnnouncements := OrderedCollection new.
				decided ].
	remoteRunner ifNil: [ ^ self ].
	pending do: [ :each | each value ]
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
	"Answer a boolean indicating whether the watchdog may replace workers that the runner stopped on purpose"

	^ autoRestart and: [ state ~= #sessionIdChanged ]
]

{ #category : #testing }
GtRrWorkerManager >> canStartWorkers [
	"Answer a boolean indicating whether the watchdog may start workers to replace those that failed"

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
	The restarts stopped announcement is made outside sharedAccess, see #announcePending: it reads the end of the last failed worker's log.
	Must be called within sharedAccess."

	| announcement |
	restartsStopped ifTrue: [ ^ self ].
	failures
		removeAllSuchThat: [ :each | aDateAndTime - each key > self failureWindow ].
	(autoRestart and: [ failures size >= self maxFailures ]) ifFalse: [ ^ self ].
	restartsStopped := true.
	announcement := self newRestartsStoppedAnnouncement.
	self
		defer: [ announcement lastErrorLine: (self lastErrorLineIn: announcement lastLogFile).
			remoteRunner announceAndLog: announcement.
			remoteRunner announceStatusMessageWithString: announcement reason ]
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
GtRrWorkerManager >> deferStatusMessage: aString [
	"Announce the status message aString at the next #announcePending, outside sharedAccess.
	Must be called within sharedAccess."

	self defer: [ remoteRunner announceStatusMessageWithString: aString ]
]

{ #category : #accessing }
GtRrWorkerManager >> failureWindow [
	"Worker failures older than this are forgotten"

	^ 10 minutes
]

{ #category : #accessing }
GtRrWorkerManager >> failures [
	"Answer the recent worker failures, associations of the exit time and the worker index"

	^ failures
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
	It checks the workers when signalled, or every 30 seconds, until #watchdogContinuesFor: answers false.
	Must be called within sharedAccess."

	| run semaphore |
	run := watchdogRun.
	semaphore := watchdogSemaphore.
	watchdogActive := true.
	watchDog := [ [ self watchdogContinuesFor: run ]
			whileTrue: [ semaphore waitTimeoutSeconds: 30.
				self runWatchdogPassFor: run ] ]
			forkNamed: 'GtRrWorkerManager local watch dog'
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
GtRrWorkerManager >> gtProcessesFor: aView [
	<gtView>

	^ aView list
		title: 'Processes';
		priority: 20;
		items: [ processes ];
		actionUpdateButton.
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
	changesSync := true.	"The LanguageLinkSettings are used to determine the executable, image and working directory"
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
	startingCount := 0.
	pendingAnnouncements := OrderedCollection new.
	watchdogRun := 0.
	watchdogActive := false
]

{ #category : #private }
GtRrWorkerManager >> isReplacedOnExit: aProcess [
	"Answer a boolean indicating whether the watchdog will replace aProcess when it sees it exited, i.e. the runner stopped it on purpose or assigned it a task"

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
	"Answer the number of workers that may fail within the failure window before restarts are stopped"

	^ self poolSize // 2 max: 3
]

{ #category : #private }
GtRrWorkerManager >> missingWorkerCountReplacing: aNumberReplaceable [
	"Answer how many workers the watchdog should start to reach the pool size, counting the workers being started.
	Once the restarts are stopped, or without automatic restart, only the workers requested since the last pass (startup, pool growth) and, if allowed, the workers that just exited and are replaceable (stopped on purpose by the runner, or assigned a task) are started, otherwise the pool would drain, see #noteExitedProcesses:at:.
	Must be called within sharedAccess."

	| missing |
	missing := self poolSize - processes size - startingCount max: 0.
	self canStartWorkers ifTrue: [ ^ missing ].
	^ missing
		min: pendingStarts
				+ (self canReplaceStoppedWorkers ifTrue: [ aNumberReplaceable ] ifFalse: [ 0 ])
]

{ #category : #private }
GtRrWorkerManager >> newRestartsStoppedAnnouncement [
	"Answer the announcement describing why the restarts were stopped.
	The log is the one of the last failed worker that has one (a worker that couldn't be started has none). Its last error line is read outside sharedAccess, see #checkFailuresAt:.
	Must be called within sharedAccess."

	| lastLogFile |
	lastLogFile := failures reversed
			detect: [ :each | each value isNotNil ]
			ifFound: [ :each | self logFileForIndex: each value ]
			ifNone: [ nil ].
	^ GtRrWorkerRestartsStoppedAnnouncement new
		reason: self restartsStoppedDescription;
		failures: failures asArray;
		poolSize: self poolSize;
		runningWorkerCount: (processes select: #isRunning) size;
		lastLogFile: lastLogFile
]

{ #category : #private }
GtRrWorkerManager >> newWorkerLocalProcessArgumentsFor: someSettings [
	"Answer the command line arguments of the last worker started, see #newWorkerLocalProcessArgumentsFor:index:"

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
	process terminateOnShutdown.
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
		or: [ startingCount + pendingStarts > 0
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
	- otherwise, i.e. exited on its own before running a task: a failure, see #checkFailuresAt:.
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
GtRrWorkerManager >> recordStartedProcesses: aCollection reserved: anInteger run: aRun error: anErrorOrNil [
	"Record the worker processes started outside sharedAccess (index -> process) and answer them.
	If the receiver stopped running meanwhile (shut down, or started again), terminate them instead and answer an empty collection: nothing else would stop them.
	A worker that couldn't be started counts as a failure.
	Must be called within sharedAccess."

	startingCount := startingCount - anInteger.
	(state = #running and: [ watchdogRun = aRun ])
		ifFalse: [ aCollection do: [ :each | each value terminate ].
			^ #() ].
	aCollection
		do: [ :each | 
			self recordProcess: each value index: each key.
			processes add: each value ].
	anErrorOrNil ifNotNil: [ :anError | self noteFailedStart: anError ].
	^ aCollection collect: [ :each | each value ]
]

{ #category : #'api - worker' }
GtRrWorkerManager >> registerWorker: aWorkerConnection [
	"Do nothing"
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
GtRrWorkerManager >> reserveWorkerIndices: anInteger [
	"Answer anInteger new worker indices (Strings) for workers about to be started, see #startWorkerProcessesIndexed:into:.
	They count as starting until #recordStartedProcesses:reserved:run:error:.
	Must be called within sharedAccess."

	startingCount := startingCount + anInteger.
	^ (1 to: anInteger)
		collect: [ :each | (workerIndex := workerIndex + 1) asString ]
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
	"Forget the worker failures and let the watchdog start workers up to the pool size again.
	Do nothing unless the restarts were stopped and the receiver is running (not stopped, same image session)"

	remoteRunner
		critical: [ (restartsStopped and: [ self isRunning ])
				ifTrue: [ self removeExitedProcesses.
					failures removeAll.
					restartsStopped := false.
					self deferAnnouncement: GtRrWorkerRestartsResumedAnnouncement new.
					self wakeWatchdog ] ].
	self announcePending
]

{ #category : #private }
GtRrWorkerManager >> runWatchdogPassFor: aRun [
	"Run a watchdog pass, unless a newer run started.
	An error unwinds the pass, which releases sharedAccess, and is emitted as a signal once released. The watchdog carries on with its next pass"

	| error |
	watchdogRun = aRun ifFalse: [ ^ self ].
	[ self watchDogCheck ]
		on: Error
		do: [ :ex | 
			error := ex.
			ex return: nil ].
	error
		ifNotNil: [ GtRrWorkerManagerWatchdogErrorSignal new
				exception: error;
				emit ]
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
	The watchdog isn't terminated, it might be starting workers: it terminates them itself, see #recordStartedProcesses:reserved:run:error:, then ends"

	self
		criticalIfRunner: [ state := #stopped.
			watchDog := nil.
			processes do: #terminate.
			processes removeAll.
			processIndices removeAll.
			stoppedWorkerIndices removeAll.
			taskedWorkerIndices removeAll.
			pendingStarts := 0 ].	"Let a waiting watchdog end now"
	self signalWatchdog
]

{ #category : #'start-stop' }
GtRrWorkerManager >> signalWatchdog [
	"Signal the watchdog to check immediately"

	watchdogSemaphore signal.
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
	"Start a new run of the watchdog, the only process that starts workers while the receiver is running, see #watchDogCheck.
	The watchdog of a previous run ends on its own.
	Must be called within sharedAccess."

	state := #running.
	currentSession := SessionManager default currentSession.
	watchdogRun := watchdogRun + 1.
	watchdogSemaphore := Semaphore new.
	self forkWatchdog
]

{ #category : #private }
GtRrWorkerManager >> startWorkerProcessesIndexed: aCollection into: started [
	"Start a worker process for each of the supplied worker indices, adding index -> process to started.
	Stop at the first worker that can't be started and answer its error, or nil: it counts as one failure, and a later watchdog pass tries again.
	An error doesn't abort the watchdog pass, the processes already started must be recorded.
	Must be called outside sharedAccess: starting a process takes time, and on Windows each worker gets a second before the next one starts"

	| isWindows |
	isWindows := OSPlatform current isWindows.
	aCollection
		doWithIndex: [  "Pharo writes a number of files during startup.
		Windows locks these files causing the workers to fail during startup,
		give each worker a fighting chance to get going.":index :count | 
			(isWindows and: [ count > 1 ]) ifTrue: [ 1 second wait ].
			[ started add: index -> (self newWorkerProcessIndex: index) ]
				on: Error
				do: [ :ex | 
					GtRrWorkerStartErrorSignal new
						exception: ex;
						emit.
					^ ex ] ].
	^ nil
]

{ #category : #'start-stop' }
GtRrWorkerManager >> startup [

	self startLocalWorkers.
]

{ #category : #accessing }
GtRrWorkerManager >> state [

	^ state
]

{ #category : #ui }
GtRrWorkerManager >> summaryAttributes [

	^ OrderedCollection new
		add: { #Running. self isRunning. self. };
		add: { #ProcessCount. self processCount. processes. };
		yourself
]

{ #category : #private }
GtRrWorkerManager >> wakeWatchdog [
	"Let the watchdog check the workers now.
	Fork it again if it ended, e.g. without automatic restart it ends once no worker process is left.
	Must be called within sharedAccess."

	state = #running ifFalse: [ ^ self ].
	watchdogActive ifFalse: [ self forkWatchdog ].
	self signalWatchdog
]

{ #category : #private }
GtRrWorkerManager >> watchDogCheck [
	"Check for workers that exited, then start the missing workers up to the pool size if appropriate, see #missingWorkerCountReplacing:.
	Workers that exit on their own before running a task are failures, see #noteExitedProcesses:at:.
	sharedAccess is held only to decide and record: the worker processes are started, the worker logs read and the announcements made outside it"

	| run exited indices started startError kept |
	state = #running ifFalse: [ ^ self ].	"Terminate if the session has changed to prevent the possibility of accidentally starting workers because the image was saved in an inconsistent state."
	currentSession = SessionManager default currentSession
		ifFalse: [ state := #sessionIdChanged.
			^ self ].	"Decide which workers to replace and how many to start"
	self
		criticalIfRunner: [ | replaceable |
			run := watchdogRun.
			exited := processes reject: #isRunning.
			processes removeAll: exited.
			replaceable := self noteExitedProcesses: exited at: DateAndTime now.
			indices := self
					reserveWorkerIndices: (self missingWorkerCountReplacing: replaceable size).
			pendingStarts := 0 ].	"Start them"
	started := OrderedCollection new.
	[ startError := self startWorkerProcessesIndexed: indices into: started ]
		ifCurtailed: [ self criticalIfRunner: [ startingCount := startingCount - indices size ].
			started do: [ :each | each value terminate ] ].	"Record them"
	self
		criticalIfRunner: [ kept := self
					recordStartedProcesses: started
					reserved: indices size
					run: run
					error: startError.
			exited
				withIndexDo: [ :each :index | 
					self
						deferAnnouncement: (GtRrWorkerReplacedAnnouncement new
								oldProcess: each;
								newProcess: (kept at: index ifAbsent: [ nil ])) ] ].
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

{ #category : #'api - worker' }
GtRrWorkerManager >> workerAssignedTask: aWorkerConnection [
	"The runner assigned a task to the supplied worker.
	From now on its exit is not a failure: a worker that exits while running a task (e.g. a test that crashes the VM) is handled by the task retry strategy, and the watchdog replaces it, see #noteExitedProcesses:at:.
	Must be called within sharedAccess."

	aWorkerConnection attributes
		at: #gtRrWorkerIndex
		ifPresent: [ :index | (processIndices includes: index) ifTrue: [ taskedWorkerIndices add: index ] ]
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
	Its exit is not a failure."

	aWorkerConnection attributes
		at: #gtRrWorkerIndex
		ifPresent: [ :index | 
			remoteRunner critical: 
				[ (processIndices includes: index) ifTrue: 
					[ stoppedWorkerIndices add: index ] ] ]
]
