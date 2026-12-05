Class {
	#name : #GtRrWorkerExamples,
	#superclass : #Object,
	#traits : 'TAssertable',
	#classTraits : 'TAssertable classTrait',
	#instVars : [
		'runner',
		'process'
	],
	#category : #'RemoteRunner-Examples'
}

{ #category : #private }
GtRrWorkerExamples >> cleanUp [

	runner ifNotNil:
		[ runner stop.
		runner := nil ].
	process ifNotNil:
		[ process isTerminated ifFalse: [ process terminate ].
		process := nil ]
]

{ #category : #examples }
GtRrWorkerExamples >> commandLineConnectionStrategyIsFound [
	"Each connection strategy id, passed on the worker command line as GtRrWorkerManager>>#newWorkerLocalProcessArgumentsFor: passes it (a String), is found in the worker's connection strategy lookup"

	<gtExample>
	<return: #Array>
	| strategyIds |
	strategyIds := GtRrWorker connectionStrategyLookup keys asArray
			collect: [ :aStrategyId | 
				| commandLine strategyId |
				commandLine := GtRrWorkerClapCommand commandLineCommand
						match: {'remoteRunnerWorker'.
								'--connectionStrategy'.
								aStrategyId asString}.
				strategyId := GtRrWorkerClapCommand new connectionStrategyIdIn: commandLine.
				self assert: (GtRrWorker connectionStrategyLookup includesKey: strategyId).
				strategyId ].

	self
		assert: (GtRrWorkerClapCommand new
				connectionStrategyIdIn: (GtRrWorkerClapCommand commandLineCommand match: #('remoteRunnerWorker'))) isNil.

	^ strategyIds
]

{ #category : #examples }
GtRrWorkerExamples >> commandLineWithAttributes [
	"Demonstrate parsing the Remote Runner Worker command line"

	<gtExample>
	<return: #ClapNamedMatch>
	| commandLine attributes |
	commandLine := GtRrWorkerClapCommand commandLineCommand
			match: #('remoteRunnerWorker' '--serverSocketAddress' '7084' '--attribute' 'attr1' 'v1' '--attribute' 'attr2' 'v2').

	self assert: (commandLine at: #log
				ifPresent: [ true ]
				ifAbsent: [ false ]) 
			equals: false.
	self
		assert: ((commandLine at: #serverSocketAddress) at: #address) value
		equals: '7084'.
	attributes := commandLine
			occurrencesOf: #attribute
			collect: [ :attr | 
				{(attr at: #key) value.
					(attr at: #value) value} ].
	self assert: attributes asArray equals: #(#('attr1' 'v1') #('attr2' 'v2')).

	^ commandLine
]

{ #category : #examples }
GtRrWorkerExamples >> commandLineWithChanges [
	"Demonstrate parsing the Remote Runner Worker command line"

	<gtExample>
	<return: #ClapNamedMatch>
	| commandLine |
	commandLine := GtRrWorkerClapCommand commandLineCommand
			match: #('remoteRunnerWorker' '--serverSocketAddress' '7084' '--changesSync' '--changesFile' '/path/to/file').

	self assert: (commandLine at: #log
				ifPresent: [ true ]
				ifAbsent: [ false ]) value 
			equals: false.
	self
		assert: ((commandLine at: #serverSocketAddress) at: #address) value
		equals: '7084'.
	self
		assert: (commandLine
				at: #changesSync
				ifPresent: [ true ]
				ifAbsent: [ false ]).
	commandLine
		at: #changesFile
		ifPresent: [ :arg | self assert: (arg at: #changesFilename) value equals: '/path/to/file' ]
		ifAbsent: [ AssertionFailure signal: '#changesFile not found' ].

	^ commandLine
]

{ #category : #examples }
GtRrWorkerExamples >> commandLineWithStrategy [
	"Demonstrate parsing the Remote Runner Worker command line"

	<gtExample>
	<return: #ClapNamedMatch>
	| commandLine connectionStrategyId |
	commandLine := GtRrWorkerClapCommand commandLineCommand match: #('remoteRunnerWorker').

	connectionStrategyId := (GtRrWorkerClapCommand new connectionStrategyIdIn: commandLine)
			ifNil: [ #perMessage ].

	self assert: connectionStrategyId equals: #perMessage.


	commandLine := GtRrWorkerClapCommand commandLineCommand
			match: #('remoteRunnerWorker' '--connectionStrategy' 'single').

	connectionStrategyId := (GtRrWorkerClapCommand new connectionStrategyIdIn: commandLine)
			ifNil: [ #perMessage ].

	self assert: connectionStrategyId equals: #single.


	^ commandLine
]

{ #category : #examples }
GtRrWorkerExamples >> commandLineWithStrictSymbolComparison [
	"The worker command line accepts --strictSymbolComparison, which GtRrWorkerManager passes when the runner compares strictly"

	<gtExample>
	<return: #ClapNamedMatch>
	| commandLine |
	commandLine := GtRrWorkerClapCommand commandLineCommand
			match: #('remoteRunnerWorker' '--serverSocketAddress' '7084' '--strictSymbolComparison').
	self assert: commandLine context allValidations isSuccess.
	self
		assert: (commandLine
				at: #strictSymbolComparison
				ifPresent: [ true ]
				ifAbsent: [ false ]).
	^ commandLine
]

{ #category : #examples }
GtRrWorkerExamples >> commandLineWithoutAttributes [
	"Demonstrate parsing the Remote Runner Worker command line"
	<gtExample>
	<return: #ClapNamedMatch>
	| commandLine |

	commandLine := GtRrWorkerClapCommand commandLineCommand
			match: #('remoteRunnerWorker' '--log' '--serverSocketAddress' '7084').

	self assert: (commandLine at: #log
				ifPresent: [ true ]
				ifAbsent: [ false ]) value 
			equals: true.
	self
		assert: ((commandLine at: #serverSocketAddress) at: #address) value
		equals: '7084'.

	^ commandLine
]

{ #category : #examples }
GtRrWorkerExamples >> pharoDebugLog [
	<gtExample>
	"Check that workers aren't writing to the standard PharoDebug.log file.
	This test is only valid when run in the context of a headless worker."
	| pharoDebugLogDir |

	pharoDebugLogDir := Smalltalk logFileName asFileReference parent asAbsolute.
	GtRrWorker isCommandLineWorker ifTrue: [ 
		self
				assert: Smalltalk logFileName ~= 'PharoDebug.log'
				description: 'Smalltalk log file is named PharoDebug.log'.
		{FileLocator imageDirectory asAbsolute.
		FileLocator workingDirectory asAbsolute}
			do: [ :dir | 
				self
					assert: pharoDebugLogDir ~= dir
					description: [ 'PharoDebug.log is in ' , dir fullName ] ] ]
]

{ #category : #examples }
GtRrWorkerExamples >> strictSymbolComparisonIsRequestedByTheAttributeOrTheCommandLine [
	"GtRrWorker>>#enableStrictSymbolComparison enables strict comparison in a worker whose attribute strictSymbolComparison is 'true'
	(set by GtRrWorkerManager), or in a command line worker started with --strictSymbolComparison"

	<gtExample>
	<return: #GtRrWorker>
	| worker |
	worker := GtRrWorker new.
	self
		deny: (worker
				isStrictSymbolComparisonRequestedByArguments: #('GlamorousToolkit.image' 'clap' 'remoteRunnerWorker' '--serverSocketAddress' '7084')).
	self
		assert: (worker
				isStrictSymbolComparisonRequestedByArguments: #('GlamorousToolkit.image' 'clap' 'remoteRunnerWorker' '--serverSocketAddress' '7084' '--strictSymbolComparison')).
	self
		deny: (worker
				isStrictSymbolComparisonRequestedByArguments: #('GlamorousToolkit.image' '--interactive' '--strictSymbolComparison')).
	worker attributes at: 'strictSymbolComparison' put: 'true'.
	self
		assert: (worker
				isStrictSymbolComparisonRequestedByArguments: #('GlamorousToolkit.image' 'clap' 'remoteRunnerWorker' '--serverSocketAddress' '7084')).
	^ worker
]

{ #category : #private }
GtRrWorkerExamples >> waitOn: aSemaphore description: descriptionString [

	(aSemaphore waitTimeoutSeconds: 10)
		ifTrue: [ self error: descriptionString ]
]

{ #category : #examples }
GtRrWorkerExamples >> workerControlChannelCommandTimeout [
	"Demonstrate timing out the worker when a control channel command doesn't respond in time"
	<gtExample>
	<noTest>
	<after: #cleanUp>
	| workerConnection semaphore registered timeoutScheduled timeoutAnnounced unregistered |

	self assert: runner isNil.
	semaphore := Semaphore new.
	registered := timeoutScheduled := timeoutAnnounced := unregistered := false.
	runner := GtRemoteRunner new
		port: 7082;
		managerStartupAndShutdown: GtRrLocalManagerStartupAndShutdown new;
		workerTimeout: 2 seconds.
	runner managerStartupAndShutdown
		poolSize: 1;
		connectionStrategyId: #single;
		autoRestart: false.
	runner
		when: GtRrWorkerControlChannelRegisteredAnnouncement 
			do: [ :ann | 
				registered := true.
				semaphore signal ] 
			for: self;
		when: GtRrTimeoutScheduledAnnouncement
			do: [ :ann | 
				timeoutScheduled := true.
				semaphore signal ] 
			for: self;
		when: GtRrWorkerTimeoutAnnouncement
			do: [ :ann | 
				timeoutAnnounced := true.
				semaphore signal ] 
			for: self;
		when: GtRrWorkerUnregisteredAnnouncement
			do: [ :ann | 
				unregistered := true.
				semaphore signal ] 
			for: self.
	runner start.
	self waitOn: semaphore description: 'Didn''t get worker control channel'.
	self assert: registered.
	workerConnection := runner registeredWorkers anyOne.

	process := [ 
		[ workerConnection commandEvaluate: '1 minute wait' ]
			on: PharoLinkServerConnectionLost 
			do: [ :ex | ] ] fork.

	#(GtRrTimeoutScheduledAnnouncement GtRrWorkerTimeoutAnnouncement GtRrWorkerUnregisteredAnnouncement) do: [ :announcement |
		self waitOn: semaphore description: 'Didn''t receive: ', announcement printString ].

	self assert: timeoutScheduled.
	self assert: timeoutAnnounced.
	self assert: unregistered.
	self assert: runner registeredWorkerCount equals: 0.
	^ runner.
]

{ #category : #examples }
GtRrWorkerExamples >> workerInImage [
	"Confirm that tasks with the {{gtClass:GtRrInImageConstraint}} are assigned to the in-image worker"
	<gtExample>
	<return: #GtRrWorkerExamples>
	| inImageWorker inImageTask semaphore remoteWorkerTask |
	
	runner := GtRemoteRunner new.
	runner port: #none.
	inImageWorker := GtRrInImageWorker new
			remoteRunner: runner;
			start.
	runner start.

	semaphore := Semaphore new.
	runner 
		when: GtRrTaskCompletedAnnouncement 
		do: [ semaphore signal ]
		for: self.
	inImageTask := GtRrScriptTask script: '#done'.
	inImageTask constraint: GtRrInImageConstraint new.
	runner submitJob: inImageTask asJob.
	self
		waitOn: semaphore
		description: 'Task didn''t complete in time'.
	self assert: inImageTask isFinished.

	remoteWorkerTask := GtRrScriptTask script: '#done'.
	remoteWorkerTask constraint: GtRrInImageConstraint new not.
	runner submitJob: remoteWorkerTask asJob.	"Since the runner doesn't have a remote worker, the task will be stuck"
	self assert: remoteWorkerTask state equals: #notStarted.
	self assert: runner taskQueue size equals: 1
]

{ #category : #examples }
GtRrWorkerExamples >> workerShouldApplyEntries [
	"Check the behaviour of {{gtMethod:GtRrWorker>>#shouldApply:with:|}}"
	<gtExample>
	| sessionIds sessionId worker omEntry omReference |

	sessionIds := GtRrChangesSync default sessionHistory.
	sessionId := sessionIds detect: [ :anOmReference | | localNumber |
			localNumber := [ anOmReference localName asNumber ]
				on: Error
				do: [ :ex | 0 ].
			localNumber > 1 ]
		ifFound: [ :anOmReference | anOmReference ]
		ifNone: [ self error: 'Unexpected sessionIds' ].
	worker := GtRrWorker new.
	omEntry := OmEntry new initializeWithContent: nil.

	omReference := sessionId copy.
	omReference initializeWithLocalName: '1' globalName: omReference globalName.
	omEntry tags at: #self put: omReference.
	self deny: (worker shouldApply: omEntry with: sessionIds).
	
	omReference initializeWithLocalName: (sessionId localName asNumber + 1) asString globalName: omReference globalName.
	omEntry tags at: #self put: omReference.
	self assert: (worker shouldApply: omEntry with: sessionIds).

	omReference initializeWithLocalName: sessionId localName globalName: UUID new asString.
	omEntry tags at: #self put: omReference.
	self assert: (worker shouldApply: omEntry with: sessionIds).
]

{ #category : #examples }
GtRrWorkerExamples >> workerStartupActions [
	<gtExample>
	<return: #GtRrWorker>
	| worker orderKey |
	orderKey := #GtRrWorkerExamplesStartupActionOrder.
	EpMonitor disableDuring: [
		[ Smalltalk globals at: orderKey put: OrderedCollection new.
		GtRrWorker
			compile: 'gtRrWorkerExamplesSecondStartupAction
	<gtWorkerStartupAction>
	^ (GtRrWorkerStartupScriptAction script: ''(Smalltalk globals at: #GtRrWorkerExamplesStartupActionOrder) add: #second'')
		title: ''Second action'';
		priority: 20;
		yourself'
			classified: 'examples'.
		GtRrWorker
			compile: 'gtRrWorkerExamplesFirstStartupAction
	<gtWorkerStartupAction>
	^ (GtRrWorkerStartupScriptAction script: ''(Smalltalk globals at: #GtRrWorkerExamplesStartupActionOrder) add: #first'')
		title: ''First action'';
		priority: 10;
		yourself'
			classified: 'examples'.
		GtRrInImageWorker
			compile: 'gtRrWorkerExamplesSubclassStartupAction
	<gtWorkerStartupAction>
	^ (GtRrWorkerStartupScriptAction script: ''(Smalltalk globals at: #GtRrWorkerExamplesStartupActionOrder) add: #subclass'')
		title: ''Subclass action'';
		priority: 5;
		yourself'
			classified: 'examples'.
		worker := GtRrWorker new runWorkerStartupActions.
		self
			assert: (Smalltalk globals at: orderKey) asArray
			equals: #(first second) ]
			ensure: [
				GtRrWorker removeSelector: #gtRrWorkerExamplesFirstStartupAction.
				GtRrWorker removeSelector: #gtRrWorkerExamplesSecondStartupAction.
				GtRrInImageWorker removeSelector: #gtRrWorkerExamplesSubclassStartupAction.
				Smalltalk globals removeKey: orderKey ifAbsent: [ ] ] ].
	^ worker
]

{ #category : #examples }
GtRrWorkerExamples >> workerStartupBlockAction [
	<gtExample>
	<return: #GtRrWorkerStartupBlockAction>
	| action result |
	action := GtRrWorkerStartupBlockAction block: [ 40 + 2 ].
	action
		title: 'Answer the ultimate question';
		priority: 17.
	result := action run.
	self assert: action title equals: 'Answer the ultimate question'.
	self assert: action priority equals: 17.
	self assert: action block value equals: 42.
	self assert: result equals: 42.
	^ action
]

{ #category : #examples }
GtRrWorkerExamples >> workerStartupScriptAction [
	<gtExample>
	<return: #GtRrWorkerStartupScriptAction>
	| action result |
	action := GtRrWorkerStartupScriptAction script: '40 + 2'.
	action
		title: 'Answer the ultimate question';
		priority: 17.
	result := action run.
	self assert: action title equals: 'Answer the ultimate question'.
	self assert: action priority equals: 17.
	self assert: action script equals: '40 + 2'.
	self assert: result equals: 42.
	^ action
]

{ #category : #examples }
GtRrWorkerExamples >> workerStartupScripts [
	<gtExample>
	<return: #GtRrWorkerExamples>
	EpMonitor
		disableDuring: [ [ GtRrWorker
				compile: 'gtRrWorkerExamplesStartupScript
	<gtWorkerStartupScript>

	attributes at: #startupScriptExampleExecuted put: true.'
				classified: 'examples'.
			GtRrInImageWorker
				compile: 'gtRrWorkerExamplesStartupScript
	<gtWorkerStartupScript>

	attributes at: #inImageStartupScriptExampleExecuted put: true.'
				classified: 'examples'.
			self
				assert: (GtRrWorker new runWorkerStartupScripts attributes
						at: #startupScriptExampleExecuted).
			self
				deny: (GtRrWorker new runWorkerStartupScripts attributes
						includesKey: #inImageStartupScriptExampleExecuted).
			self
				assert: (GtRrInImageWorker new runWorkerStartupScripts attributes
						at: #inImageStartupScriptExampleExecuted).
			self
				deny: (GtRrInImageWorker new runWorkerStartupScripts attributes
						includesKey: #startupScriptExampleExecuted) ]
				ensure: [ GtRrWorker removeSelector: #gtRrWorkerExamplesStartupScript.
					GtRrInImageWorker removeSelector: #gtRrWorkerExamplesStartupScript ] ]
]
