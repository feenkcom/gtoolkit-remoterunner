"
nil
"
Class {
	#name : #GtRrWorker,
	#superclass : #Object,
	#instVars : [
		'uid',
		'attributes',
		'connectionStrategy',
		'resultQueue',
		'lastHeartbeat',
		'heartbeatProcess',
		'heartbeatDelay',
		'stopFlag',
		'executionContext',
		'readProcess',
		'exceptionHandlingStrategy',
		'logger'
	],
	#category : #'RemoteRunner-Worker'
}

{ #category : #clap }
GtRrWorker class >> connectionStrategyLookup [

	^ {#perMessage -> [GtRrWorkerConnectionPerMessageStrategy new].
	#single -> [GtRrWorkerSingleConnectionStrategy new].
	#stompMq -> [GtRrMqWorkerConnectionStrategy new]}
			asDictionary
]

{ #category : #accessing }
GtRrWorker class >> heartbeatDelay [
	"Answer the Duration between heartbeats"

	^ 20 seconds
]

{ #category : #testing }
GtRrWorker class >> isCommandLineWorker [
	"Answer a boolean indicating whether a GtRrWorker was started from the command line"

	^ Smalltalk commandLine argumentsInclude: GtRrWorkerClapCommand commandLineName asString
]

{ #category : #clap }
GtRrWorker class >> logFilenameFor: aGtRrWorker [
	"Answer a beacon log file name for the worker.
	This is now a fallback if `--logPrefix` is not supplied."
	| pid |

	pid := GtOsSystemInfo current currentProcessId.
	^ 'gtrrworker-' , pid asString , '.log'.
]

{ #category : #debugging }
GtRrWorker class >> lslhImageDir [
	"Answer a directory list of the image directory.
	Typically used for debugging remote workers."
	 | proc command |

	 command := OSPlatform current isUnix ifTrue: 
	 	[ 'ls -lh' ]
	 ifFalse:
	 	[ 'dir' ].
	 proc := GtSubprocessWithInMemoryOutput new shellCommand: command.
	 proc runAndWait.
	 proc isSuccess ifFalse: [ ^ 'Failed to run command' ].
	 ^ proc stdout
]

{ #category : #private }
GtRrWorker class >> newPharoApplication: aString [

	^ PharoLinkApplication newWith:
		  (PharoLinkApplication defaultSettings
			   serverProcessClass: LanguageLinkManualProcess;
			   serverSocketAddress: (LanguageLinkSocketAddress from: aString);
			   debugMode: true;
			   yourself)
]

{ #category : #'instance creation' }
GtRrWorker class >> newPharoLinkServer: aString [

	^ PharoLinkServer new
		  listenPort: aString;
		  yourself
]

{ #category : #'instance creation' }
GtRrWorker class >> serverSocketAddress: aString [
	| worker |

	worker := self new.
	worker connectionStrategy socketAddress: aString.
	^ worker.
]

{ #category : #'attribute names' }
GtRrWorker class >> stompMqQueueNames [

	^ 'stompMqQueueNames'
]

{ #category : #accessing }
GtRrWorker class >> strictSymbolComparisonAttributeName [
	"The attribute with which GtRrWorkerManager asks a worker to compare Strings and Symbols strictly"

	^ 'strictSymbolComparison'
]

{ #category : #observer }
GtRrWorker >> addObserver [
	^self connectDuring: [:application |
		| commandFactory observer |
		commandFactory := application newCommandFactory.
		observer := commandFactory
			observerFromCallback: [:message | self command: message].
		observer setByValue.
		"register needs to keep request alive to keep observer alive"
		commandFactory
			send: ('GtAssignedRemoteRunner addObserver: {1} toWorkerId: ''{2}'''
				format: {
					observer pharoLinkFormattedCode. uid})]
]

{ #category : #private }
GtRrWorker >> applyImageSyncEntries: imageSyncEntries addressString: aString [
	"Apply the supplied OmEntries.
	Answer the number of entries supplied
	(entries in the receiver's session history are not applied)."
	<return: #Integer>
	| stonReader sessionIds count |

	stonReader := STONReader on: (imageSyncEntries entriesReadStream
		ifNil: [ ^ self ]).
	sessionIds := GtRrChangesSync default sessionHistory.
	count := 0.
	[ [ stonReader atEnd ] whileFalse:
		[ self applyOmbuEntry: stonReader next 
			remoteAddressString: aString
			sessionIds: sessionIds.
		count := count + 1. ] ]
				ensure: [ stonReader close ].
	^ count
]

{ #category : #private }
GtRrWorker >> applyOmbuEntry: anOmbuEntry remoteAddressString: aRemoteAddressString sessionIds: sessionIds [
	"Apply the supplied OmEntry if it isn't in the supplied session history"
	| shouldApply |

	GtRrWorkerApplyChangeStartingSignal new
		initializeFromOmbuEntry: anOmbuEntry;
		remoteAddressString: aRemoteAddressString;
		workerId: self uid;
		emit.

	shouldApply := self shouldApply: anOmbuEntry with: sessionIds.
	shouldApply ifTrue:
		[ anOmbuEntry content accept: GtExportedEventApplyVisitor new ].
	      
	GtRrWorkerApplyChangeCompletedSignal new
		initializeFromOmbuEntry: anOmbuEntry;
		remoteAddressString: aRemoteAddressString;
		workerId: self uid;
		applied: shouldApply;
		emit.
]

{ #category : #accessing }
GtRrWorker >> attributes [
 
	^ attributes
]

{ #category : #logging }
GtRrWorker >> beaconAnnouncements [
	| announcements |

	announcements := AnnouncementSetWithExclusions withAll: 
		{GtRemoteRunnerAnnouncement , GtRemoteRunnerSignal , PharoLinkSignal, 
		GtAwsWebServiceCommandSignal,
		LanguageLinkEventSignal , StringSignal,
		StampSignals}.
	announcements addExclusions: ContextStackSignal allSubclasses.
	^ announcements.
]

{ #category : #observer }
GtRrWorker >> command: anArray [
	"Execute the command sent from the remote runner.
	The message is encoded as { selector. arguments. lookupClass. }.
	HACK: There isn't proper error handling here.  If an error occurs, return a string describing it."
	| message result |

	GtRrWorkerCommandStartedAnnouncement new
		command: anArray;
		emit.
	result := [ 
		message := Message
			selector: anArray first asSymbol
			arguments: anArray second.
		message lookupClass: anArray third.
		message sendTo: self ]
			on: Exception
			do: [ :ex |
				GtRrWorkerCommandAnnouncement new
					command: anArray;
					message: ex printString;
					emit.
				'#ERROR: ', ex printString. ].
	GtRrWorkerCommandCompletedAnnouncement new
		command: anArray;
		message: result;
		emit.
	^ result
]

{ #category : #commands }
GtRrWorker >> commandCurrentTaskContextId [
	"Answer the current task context id, or nil if nothing is being currently executed"

	^ executionContext ifNotNil: [ executionContext taskContext taskContextId ]
]

{ #category : #commands }
GtRrWorker >> commandEvaluate: aString [
	"Evaluate the supplied string."
	| result |

	result := [ self class compiler
		source: aString;
		receiver: self;
		evaluate ]
			on: Error 
			do: [ :ex | ex return: ex messageText ].
	^ result isPharoLinkPrimitive
		ifTrue: [ result ]
		ifFalse: [ result asString ]
]

{ #category : #commands }
GtRrWorker >> commandPharoLinkServer: anInteger [
	"Start a PharoLinkServer on the supplied port number.
	Answer true if successful, or the error."
	| result |

	result := Dictionary new
		at: #succeeded put: true;
		yourself.
	[ PharoLinkServer new
		listenPort: anInteger;
		start ]
			on: Error 
			do: [ :ex | result
				at: #succeeded put: false;
				at: #messageText put: ex messageText;
				at: #trace put: self stackString ].
	^ result
]

{ #category : #commands }
GtRrWorker >> commandPing [
	"Note that we must not wait for a response, as this leads to a deadlock"

	^ #ping
]

{ #category : #commands }
GtRrWorker >> commandQuitSmalltalk [
	"Except connection closed."

	Smalltalk image snapshot: false andQuit: true
]

{ #category : #commands }
GtRrWorker >> commandTerminateTaskContextId: taskContextId [
	"Terminate the current task, confirming the context id.
	The task fails with a cancellation error; the worker keeps running.
	Answer a boolean indicating whether the task was cancelled.
	
	Warning: this interrupts the task wherever it is, so it can leave the worker image in an unknown state. Depending on exactly what the task was doing (e.g. holding a lock, compiling or loading code, writing a file), it can break the worker. If the worker misbehaves afterwards, stop it and start a new one."

	| priority canTerminate |
	"Once we start we don't want to be interrupted by the task, since it may change"
	priority := Processor activeProcess priority.
	[ Processor activeProcess priority: priority + 1.
	canTerminate := true.
	executionContext
		ifNil: [ GtRrWorkerCommandAnnouncement new
				message: taskContextId printString , ': can''t terminate: currentTaskExecution isNil';
				emit.
			canTerminate := false ]
		ifNotNil: [ executionContext taskContext taskContextId = taskContextId
				ifFalse: [ GtRrWorkerCommandAnnouncement new
						message: (String
								streamContents: [ :stream | 
									stream
										print: taskContextId;
										<< ': can''t terminate: current taskContextId = ';
										print: executionContext taskContext taskContextId ]);
						emit.
					canTerminate := false ] ].
	canTerminate
		ifTrue: [ canTerminate := executionContext
					cancelWithReason: 'received TerminateCurrentTask from RemoteRunner' ] ]
		ensure: [ Processor activeProcess priority: priority ].
	^ canTerminate
]

{ #category : #starting }
GtRrWorker >> configureConnectionStrategy [

	attributes at: 'mqLargeMessageUrl' ifPresent:
		[ :mqLargeMessageUrl |
			connectionStrategy largeMessageUrl: mqLargeMessageUrl asZnUrl ].
]

{ #category : #private }
GtRrWorker >> connectDuring: aBlock [
	"Evaluate aBlock passing in a connected PharoLinkApplication"

	^ connectionStrategy connectDuring: aBlock
]

{ #category : #accessing }
GtRrWorker >> connectionStrategy [

	^ connectionStrategy
]

{ #category : #accessing }
GtRrWorker >> connectionStrategy: aGtRrConnectionStrategy [

	connectionStrategy := aGtRrConnectionStrategy.
	connectionStrategy worker: self.
	attributes at: #workerConnectionStrategy put: connectionStrategy strategyName.
]

{ #category : #private }
GtRrWorker >> currentProcessId [
	"Answer the PID of this OS process"

	^ GtOsSystemInfo current currentProcessId
]

{ #category : #accessing }
GtRrWorker >> currentTaskContext [
	^executionContext
		ifNil: [connectionStrategy currentTaskContext]
		ifNotNil: [:context | context taskContext]
]

{ #category : #logging }
GtRrWorker >> defaultLogDir [
	<return: #String>
	"Answer the default location of worker logs"

	^ 'workerLogs'
]

{ #category : #starting }
GtRrWorker >> enableStrictSymbolComparison [
	"Compare Strings and Symbols strictly in a worker of a runner that does (GtRrWorkerManager sets the attribute strictSymbolComparison),
	or in a command line worker started with --strictSymbolComparison. The worker runs the image file, which may have been saved before
	strict comparison was enabled in the runner, so enable it first"

	<gtWorkerStartupScript>
	(self isStrictSymbolComparisonRequestedByArguments: GtStrictSymbolComparisonFlag commandLineArguments)
		ifFalse: [ ^ self ].
	GtStrictSymbolInstallation new enableStrictSymbolComparison.
	GtStrictSymbolComparisonFlag setStrictComparison
]

{ #category : #accessing }
GtRrWorker >> exceptionHandlingStrategy [

	^ exceptionHandlingStrategy
]

{ #category : #accessing }
GtRrWorker >> exceptionHandlingStrategy: anObject [

	exceptionHandlingStrategy := anObject
]

{ #category : #accessing }
GtRrWorker >> initialize [

	super initialize.
	uid := UUID new asString.
	"WaitfreeQueues should have only one process reading - which is the taskProcess"
	resultQueue := WaitfreeQueue new.
	"The default strategy for a remote worker is to fail the task with the error"
	exceptionHandlingStrategy := GtRrTaskHeadlessExceptionStrategy new.
	"Attributes is a dictionary of information can be json encoded.
	Additional values can be provided, or existing values overwritten, by the command line.
	This is used by the remote runner to determine which workers can run a given task (the constraints)."
	attributes := GtStringContentDictionary new
		at: #workingDirectory put: FileLocator workingDirectory resolve fullName;
		at: #id put: uid;
		at: #pid put: self currentProcessId;
		at: #platform put: OSPlatform current name;
		yourself.
	heartbeatDelay := self class heartbeatDelay.
	self connectionStrategy: GtRrWorkerSingleConnectionStrategy new.
]

{ #category : #testing }
GtRrWorker >> isRunning [

	^ connectionStrategy isNotNil and: [ 
		readProcess isNotNil and: [ 
		readProcess isTerminated not ] ]
]

{ #category : #testing }
GtRrWorker >> isStrictSymbolComparisonRequestedByArguments: aCollectionOfStrings [
	"Answer whether the worker should compare Strings and Symbols strictly: its attribute strictSymbolComparison is 'true', or it is a
	command line worker whose arguments include --strictSymbolComparison. Only a command line worker: the startup scripts also run in
	the image, e.g. GtRrWorkerExamples>>#workerStartupScripts"

	^ (attributes at: self class strictSymbolComparisonAttributeName ifAbsent: [ nil ]) = 'true'
		or: [ (aCollectionOfStrings includes: GtRrWorkerClapCommand commandLineName asString)
				and: [ GtStrictSymbolComparisonFlag isRequestedByArguments: aCollectionOfStrings ] ]
]

{ #category : #accessing }
GtRrWorker >> lastHeartbeat [
	^ lastHeartbeat
]

{ #category : #accessing }
GtRrWorker >> lastHeartbeat: anObject [
	lastHeartbeat := anObject
]

{ #category : #private }
GtRrWorker >> logAndQuit: reasonString [

	GtRrWorkerOperationShutdownAnnouncement new 
		reason: 'Quit received: ', reasonString asString;
		emit.
	Stdio stdout
		<< 'Quit received: ';
		<< reasonString asString;
		lf; flush.
	"Give other processes time to finish"
	Processor activeProcess priority: 15.
	logger ifNotNil: [ logger flushLog ].
	Smalltalk image isInteractiveGraphic 
		ifTrue: [ UIManager notify: 'GtRrWorker>>logAndQuit: ', reasonString asString ]
		ifFalse: [ Smalltalk snapshot: false andQuit: true ].
]

{ #category : #accessing }
GtRrWorker >> newTaskProcess [
	^GtRrProcessRegistry forkNamed: 'Worker Process: ' , uid
		do: 
			[[stopFlag] whileFalse: 
					[[[self stepService] repeat] on: Error
						do: 
							[:ex |
							(GtRrWorkerTaskProcessErrorAnnouncement new)
								taskContext: self currentTaskContext;
								exception: ex;
								emit.
							self onStepServiceError: ex]]]
]

{ #category : #private }
GtRrWorker >> nextTask [
	"Send any queued results and get the next task"

	^ connectionStrategy nextTask
]

{ #category : #private }
GtRrWorker >> onStepServiceError: anException [
	| message |
	
	message := String streamContents: [ :stream |
		stream
			<< 'Task process error: ';
			<< anException description asString;
			lf;
			<< anException stackString ].
	self logAndQuit: message.
]

{ #category : #accessing }
GtRrWorker >> postTaskProcessing [
	"Subclasses may use this to do any post task processing"
]

{ #category : #stepping }
GtRrWorker >> preTaskConfiguration [
	"Subclasses may use this to do any configuration prior to running a task"
]

{ #category : #private }
GtRrWorker >> registerWith: aPharoLinkApplication [
	"Register the receiver with the remote runner associated with the supplied PharoLinkApplication"

	^ connectionStrategy registerWith: aPharoLinkApplication
]

{ #category : #private }
GtRrWorker >> resetLoggers [
	SignalLogger resetAllInstances
]

{ #category : #accessing }
GtRrWorker >> resultQueue [
	^ resultQueue
]

{ #category : #private }
GtRrWorker >> retrieveChangesFromServerWith: aPharoLinkApplication [ 

	^ connectionStrategy  retrieveChangesFromServerWith: aPharoLinkApplication
]

{ #category : #startup }
GtRrWorker >> runWorkerStartupActions [
	"Run the worker startup actions defined in the receiver's class, in priority order."
	| actions |
	actions := self class methods
		select: [ :method | method hasPragmaNamed: #gtWorkerStartupAction ]
		thenCollect: [ :method | method valueWithReceiver: self ].
	(actions sorted: [ :first :second | first priority < second priority ])
		do: [ :action | action run ]
]

{ #category : #starting }
GtRrWorker >> runWorkerStartupScripts [
	"Run any worker startup scripts in the receiver's class.
	Deprecated... use #gtWorkerStartupAction instead."

	self class methods
		select: [ :method | method hasPragmaNamed: #gtWorkerStartupScript ]
		thenDo: [ :method | 
			method valueWithReceiver: self ]
]

{ #category : #private }
GtRrWorker >> sendHeartbeat [

	connectionStrategy sendHeartbeat
]

{ #category : #private }
GtRrWorker >> shouldApply: anOmbuEntry with: sessionIds [
	| omReference localNumber |
	
	omReference := anOmbuEntry tagAt: #self.
	localNumber := [ omReference localName asNumber ]
		on: Error
		do: [ :ex | ^ true ].
	^ sessionIds noneSatisfy: [ :sessionId | | idNumber |
		idNumber := [ sessionId localName asNumber ]
			on: Error
			do: [ :ex | nil ].
		omReference globalName = sessionId globalName and:
		[ localNumber <= idNumber ] ]
]

{ #category : #private }
GtRrWorker >> stackString [

	^ String streamContents: [ :stream | thisContext errorReportOn: stream ]
]

{ #category : #running }
GtRrWorker >> start [

	stopFlag := false.
	self configureConnectionStrategy.
	connectionStrategy start.
	"The server starts checking heartbeats after the worker registers.
	Start the heartbeat prior to running worker startup actions as they can potentially take longer than the heartbeat timeout."
	self startHeartbeat.
	"Run startup scripts during deprecation phase."
	self runWorkerStartupScripts.
	self runWorkerStartupActions.
	readProcess := self newTaskProcess.
]

{ #category : #starting }
GtRrWorker >> startHeartbeat [
	| expiry waitDuration zero |
	lastHeartbeat := DateAndTime now.
	expiry := lastHeartbeat + heartbeatDelay.
	zero := Duration zero.
	heartbeatProcess := GtRrProcessRegistry
				forkAt: Processor lowIOPriority
				named: 'Worker Heartbeat'
				do: 
					[[stopFlag] whileFalse: 
							[waitDuration := expiry - DateAndTime now.
							waitDuration > zero ifTrue: [waitDuration wait].
							DateAndTime now - lastHeartbeat >= heartbeatDelay
								ifTrue: [self sendHeartbeat].
							expiry := lastHeartbeat + heartbeatDelay]]
]

{ #category : #logging }
GtRrWorker >> startLoggerFor: worker arguments: args [
	| logDir logPrefix beaconFile pid pharoDebugLogFile |
	args at: #log ifAbsent: [ ^ self ].
	logDir := (args
			at: #logDir
			ifPresent: [ :arg | (arg at: #directory) value ]
			ifAbsent: [ self defaultLogDir ]) asFileReference.
	logPrefix := args
			at: #logPrefix
			ifPresent: [ :arg | (arg at: #prefix) value ]
			ifAbsent: [  ].
	self resetLoggers.
	beaconFile := logPrefix
			ifNil: [ logDir / (worker class logFilenameFor: worker) ]
			ifNotNil: [ :prefix | logDir / (prefix , '.beacon.log') ].
	Stdio stdout
		<< 'worker beacon filename set to: ';
		<< beaconFile asString;
		lf.	"Explicitly specifying PharoDebug.log on the command line has higher precedence"
	GtPharoDebugLogCli pharoDebugLogPresent
		ifFalse: [ pharoDebugLogFile := logPrefix
					ifNil: [ pid := GtOsSystemInfo current currentProcessId.
						logDir / ('worker.pharoDebug.' , pid asString , '.log') ]
					ifNotNil: [ :prefix | logDir / (prefix , '.PharoDebug.log') ].
			Smalltalk logFileName: pharoDebugLogFile fullName.
			Stdio stdout
				<< 'PharoDebug.log filename set to: ';
				<< pharoDebugLogFile fullName;
				lf;
				flush ].
	beaconFile parent ensureCreateDirectory.
	logger := StreamLoggerFlusher new
			logger: (SessionFallbackFileLogger new
					serializer: GtBeaconJsonSignalSerializer new;
					filename: beaconFile).
	logger startFor: self beaconAnnouncements.
	worker attributes
		at: #workerLogPaths
		put: (GtStringContentDictionary new
				at: #beacon put: beaconFile fullName;
				at: #PharoDebug put: Smalltalk logFileName;
				yourself).
	worker attributes
		at: #workerStdouterrLog
		ifPresent: [ :path | (worker attributes at: #workerLogPaths) at: #stdouterr put: path ]
]

{ #category : #stepping }
GtRrWorker >> stepService [
	"On each iteration:
	- send any results (while requesting the next task)
	- get the next task
	- evaluate the task
	- queue the result (success or failure)"
	| taskContext |

	taskContext := self nextTask.
	taskContext = 'quit' ifTrue: [ self logAndQuit: 'Quit Received' ].
	GtRrWorkerTaskStartingSignal new
		taskId: taskContext taskId;
		emit.
	self preTaskConfiguration.
	executionContext isNil ifFalse:
		[ self error: 'Attempt to start worker execution with existing context' ].
	taskContext executionData workerAttributes: attributes.
	executionContext := GtRrWorkerExecutionContext new
		taskContext: taskContext;
		timeout: taskContext taskTimeout;
		worker: self.
	executionContext forkAndRun.
	executionContext waitForTaskCompletion.
	executionContext stop.
	executionContext := nil.
]

{ #category : #stopping }
GtRrWorker >> stop [

	stopFlag := true.
	self stopHeartbeat.
	self stopReadProcess.
	connectionStrategy stop.
	self stopExecutionContext.
	logger ifNotNil:
		[ logger flushLog ].
]

{ #category : #stopping }
GtRrWorker >> stopAndQuit: aString [

	[ self stop  ]
		ensure: [ self logAndQuit: aString ].
]

{ #category : #stopping }
GtRrWorker >> stopExecutionContext [

	executionContext ifNotNil: [ executionContext stop ].
]

{ #category : #stopping }
GtRrWorker >> stopHeartbeat [
	"Stop the heartbeat from running"

	heartbeatProcess ifNotNil:
		[ heartbeatProcess terminate ].
]

{ #category : #stopping }
GtRrWorker >> stopReadProcess [
	"Stop the read process from running"

	readProcess ifNotNil:
		[ readProcess terminate ].
]

{ #category : #private }
GtRrWorker >> syncChangesFromFile: aFileReference [
	"Load the changes from the specified file.
	The changes are encoded as an sequence of OmEntries."
	| imageSyncEntries eventsCount |

	GtRrWorkerApplyChangesStartingSignal new
		remoteAddressString: aFileReference fullName;
		workerId: self uid;
		emit.
	imageSyncEntries := GtRrFileImageSync new entriesFile: aFileReference.
	eventsCount := self applyImageSyncEntries: imageSyncEntries 
		addressString: aFileReference fullName.
	GtRrWorkerApplyChangesCompletedSignal new
		remoteAddressString: aFileReference fullName;
		workerId: self uid;
		encodedEventsSize: aFileReference size;
		eventsCount: eventsCount;
		emit.
	^ imageSyncEntries
]

{ #category : #private }
GtRrWorker >> syncChangesFromServerWith: aConnection [ 
	| imageSyncEntries eventsCount |

	(attributes at: #changesSync ifAbsent: [ false ]) ifFalse: [ ^ #() ].

	GtRrWorkerApplyChangesStartingSignal new
		remoteAddressString: aConnection remoteAddressString;
		workerId: self uid;
		emit.
	imageSyncEntries := self retrieveChangesFromServerWith:  aConnection.
	eventsCount := self applyImageSyncEntries: imageSyncEntries 
		addressString: aConnection remoteAddressString.
	GtRrWorkerApplyChangesCompletedSignal new
		remoteAddressString: aConnection remoteAddressString;
		workerId: self uid;
		encodedEventsSize: imageSyncEntries serializedSize;
		eventsCount: eventsCount;
		emit.
	^ imageSyncEntries
]

{ #category : #private }
GtRrWorker >> syncChangesWith: aConnection [
	| changesSync changesFile |

	attributes at: #changesFile
		ifPresent: [ :filename | changesFile := self syncChangesFromFile: filename asFileReference ].
	(attributes at: #changesSync ifAbsent: [ false ])
		ifTrue: [ changesSync := self syncChangesFromServerWith: aConnection ].
	^ { changesSync. changesFile. }
]

{ #category : #accessing }
GtRrWorker >> taskDone: aTaskContext with: anObject [

	connectionStrategy taskDone: aTaskContext with: anObject
]

{ #category : #accessing }
GtRrWorker >> taskFailed: aTaskContext with: anError [

	connectionStrategy taskFailed: aTaskContext with: anError
]

{ #category : #accessing }
GtRrWorker >> uid [

	^ uid
]

{ #category : #accessing }
GtRrWorker >> uid: anObject [
	uid := anObject
]

{ #category : #private }
GtRrWorker >> unregisterWith: aPharoLinkApplication [
	"Register the receiver with the remote runner associated with the supplied PharoLinkApplication"

	^ connectionStrategy unregisterWith: aPharoLinkApplication
]
