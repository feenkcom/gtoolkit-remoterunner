"
Demonstrate behaviour of the various exception handling strategies used by the RemoteRunner worker.
"
Class {
	#name : #GtRrTaskExceptionStrategyExamples,
	#superclass : #Object,
	#traits : 'TAssertable + TGtRrExampleHelp',
	#classTraits : 'TAssertable classTrait + TGtRrExampleHelp classTrait',
	#instVars : [
		'remoteRunner',
		'worker'
	],
	#category : #'RemoteRunner-Examples'
}

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> copiedStackUnwindPreservesCheckFailure [
	<gtExample>
	<return: #PharoLinkTestCaseFailure>
	| recorder task taskContext executionContext report result |
	recorder := GtRrExamplesMessageRecorder new.
	task := GtRrExplicitExampleTask
			checkNames: {self class name -> #failureWithCopiedStackUnwind}.
	task setIgnoreNoTest.
	taskContext := GtRrTaskContext new task: task.
	executionContext := GtRrWorkerExecutionContext new
			taskContext: taskContext;
			exceptionHandlingStrategy: GtRrTaskHeadlessExceptionStrategy new;
			worker: recorder.
	[ executionContext forkAndRun.
	self waitForReportsTo: recorder ] ensure: [ executionContext stop ].
	self assert: recorder messages size equals: 1.
	report := recorder messages first.
	self assert: report selector equals: #taskDone:with:.
	self assert: report arguments second size equals: 1.
	result := report arguments second first.
	self assert: result isFailure.
	self assert: result exceptionClass equals: TestFailure.
	self
		assert: result exceptionMessageText
		equals: 'Failure from the original check'.
	self
		assert: (result exceptionTrace includesSubstring: 'failureWithCopiedStackUnwind').
	^ result
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> curtailedWithoutReportStillReported [
	"A task whose process is terminated before it reports anything is still reported once, by the forked #ifCurtailed: notification."
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrScriptTask
				script: 'Processor activeProcess terminate. #notReached'.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskHeadlessExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	executionContext forkAndRun.
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskFailed:with:.
	self assert: worker messages first arguments second messageText
		equals: 'Task process terminated unexpectedly'
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> debuggerStrategyHandleError [
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := (GtRrExampleValueTask new)
				setError;
				value: #error.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskDebuggerExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	self
		should: [executionContext runTask]
		raise: Error
		description: 'Error expected'.
	Processor yield.
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskFailed:with:
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> debuggerStrategyHandleHalt [
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrScriptTask script: 'self halt'.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskDebuggerExceptionStrategy new.
	executionContext := GtRrWorkerExecutionContext new
			taskContext: taskContext;
			exceptionHandlingStrategy: strategy;
			worker: worker.
	self
		should: [ executionContext runTask ]
		raise: Halt
		description: 'Halt expected'.
	self assert: worker messages isEmpty
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> failureWithCopiedStackUnwind [
	<gtExample>
	<noTest>
	| copiedProcess |
	[ 1 / 0 ]
		on: ZeroDivide
		do: [ :exception | 
			exception freezeUpTo: nil.
			copiedProcess := Process
					forContext: exception signalerContext
					priority: Processor userInterruptPriority ].
	[ self assert: false description: 'Failure from the original check' ]
		ensure: [ copiedProcess terminate ]
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> gtExampleDebuggerStrategyHandleError [
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrExplicitExampleTask
				examples: {#GtRrSampleExample -> #errorExample}.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskDebuggerExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	self
		shouldnt: [executionContext runTask]
		raise: Error
		description: 'Error signalled'.	"While the test will be marked failed, the task should succeed"
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskDone:with:
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> gtExampleDebuggerStrategyHandleHalt [
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrExplicitExampleTask examples: {#GtRrSampleExample -> #haltExample}.
	task setIgnoreNoTest.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskDebuggerExceptionStrategy new.
	executionContext := GtRrWorkerExecutionContext new
			taskContext: taskContext;
			exceptionHandlingStrategy: strategy;
			worker: worker.
	self
		should: [ executionContext runTask ]
		raise: Halt
		description: 'Halt expected'.
	self assert: worker messages isEmpty
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> headlessStrategyEscapingUnhandledErrorReportedOnce [
	"The reproduction from feenkcom/gtoolkit#5333: an error whose default action is evaluated escapes the task as an UnhandledError.  The headless strategy reports it exactly once, with the original error."
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrScriptTask
				script: '[ nil foo ] on: Error do: [ :e | e defaultAction ]'.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskHeadlessExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	self
		shouldnt: [executionContext runTask]
		raise: Error
		description: 'Error not handled'.
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskFailed:with:.
	self assert: worker messages first arguments second class
		equals: MessageNotUnderstood
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> headlessStrategyHandleError [
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrExampleValueTask new
			setError;
			value: #error.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskHeadlessExceptionStrategy new.
	executionContext := GtRrWorkerExecutionContext new
			taskContext: taskContext;
			exceptionHandlingStrategy: strategy;
			worker: worker.
	self
		shouldnt: [ executionContext runTask ]
		raise: Error
		description: 'Error expected'.
	self assert: worker messages first selector equals: #taskFailed:with:
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> headlessStrategyHandleHalt [
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrScriptTask script: 'self halt'.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskHeadlessExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	self
		shouldnt: [executionContext runTask]
		raise: Halt
		description: 'Halt signalled'.
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskFailed:with:
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> headlessStrategyReportsErrorOnce [
	"An error caught by the headless strategy is reported exactly once: the forked #ifCurtailed: notification doesn't report the task a second time."
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := (GtRrExampleValueTask new)
				setError;
				value: #error.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskHeadlessExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	self
		shouldnt: [executionContext runTask]
		raise: Error
		description: 'Error not handled'.
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskFailed:with:
]

{ #category : #private }
GtRrTaskExceptionStrategyExamples >> stopRunner [

	worker ifNotNil: [ worker stop ].
	worker := nil.
	remoteRunner ifNotNil: [ remoteRunner stop ].
	remoteRunner := nil.
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> successReportedOnce [
	"A task that completes normally is reported once as done, with its result."
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrExampleValueTask new value: 42.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskHeadlessExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	executionContext runTask.
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskDone:with:.
	self assert: worker messages first arguments second equals: 42
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> sunitDebuggerStrategyHandleError [
	<gtExample>
	<return: #TestFailure>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrExplicitSUnitTask
				sunitTestNames: {#GtRrSampleTest -> #testError}.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskDebuggerExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				worker: worker.
	self
		shouldnt: [strategy runTask: taskContext inContext: executionContext]
		raise: Error
		description: 'Error signalled'.	"While the test will be marked failed, the task should succeed"
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskDone:with:
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> sunitDebuggerStrategyHandleHalt [
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrExplicitSUnitTask
				sunitTestNames: {#GtRrSampleTest -> #testHalt}.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskDebuggerExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	EpMonitor disableDuring: 
			[GtRrSampleTest compile: 'testHalt
	self halt. ' classified: #test.
			self
				should: [executionContext runTask]
				raise: Halt
				description: 'Halt expected'.
			GtRrSampleTest removeSelector: #testHalt].
	Processor yield.
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskFailed:with:
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> sunitHeadlessStrategyHandleError [
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrExplicitSUnitTask
				sunitTestNames: {#GtRrSampleTest -> #testError}.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskHeadlessExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	self
		shouldnt: [executionContext runTask]
		raise: Error
		description: 'Error signalled'.	"While the test will be marked failed, the task should succeed"
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskDone:with:
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> sunitHeadlessStrategyHandleHalt [
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrExplicitSUnitTask
				sunitTestNames: {#GtRrSampleTest -> #testHalt}.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskHeadlessExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				worker: worker.
	EpMonitor disableDuring: 
			[GtRrSampleTest compile: 'testHalt
	self halt. ' classified: #test.
			self
				shouldnt: [executionContext runTask]
				raise: Halt
				description: 'Halt signalled'.
			GtRrSampleTest removeSelector: #testHalt].	"The SUnit test execption handling doesn't catch halts,
	it is caught by the task exeception handling, so the task fails."
	self waitForReportsTo: worker.
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskFailed:with:
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> taskWithDebuggerExceptionHandling [
	"Demonstrate running an SUnit test in a task"

	<gtExample>
	<after: #stopRunner>
	<return: #GtRrScriptTask>
	| task job semaphore |
	remoteRunner := GtRemoteRunner new
			port: #none;
			start.
	worker := remoteRunner managerStartupAndShutdown startInImageWorker.
	semaphore := Semaphore new.
	remoteRunner 
		when: GtRrJobCompletedAnnouncement 
		do: [ :ann | semaphore signal ]
		for: self.
	task := GtRrScriptTask
			script: '[ 1 / 0 ]
	on: UnhandledException
	do: [ :ex | #handled ]'.
	job := task asJob.
	job exceptionHandlingStrategy: GtRrTaskDebuggerExceptionStrategy new.
	remoteRunner submitJob: job.
	self
		waitOn: semaphore
		for: 30
		description: 'Job didn''t complete in time'.
	self deny: job hasErrors.
	self assert: task result equals: #handled.
	remoteRunner stop.
	^ task
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> taskWithHeadlessExceptionHandling [
	"Demonstrate running an SUnit test in a task"

	<gtExample>
	<after: #stopRunner>
	<return: #GtRrScriptTask>
	| task job semaphore |
	remoteRunner := GtRemoteRunner new
			port: #none;
			start.
	worker := remoteRunner managerStartupAndShutdown startInImageWorker.
	worker exceptionHandlingStrategy: GtRrTaskHeadlessExceptionStrategy new.
	semaphore := Semaphore new.
	remoteRunner 
		when: GtRrJobCompletedAnnouncement 
		do: [ :ann | semaphore signal ]
		for: self.
	task := GtRrScriptTask
			script: '[ 1 / 0 ]
	on: UnhandledException
	do: [ :ex | #handled ]'.
	job := remoteRunner submitJob: task asJob.
	self
		waitOn: semaphore
		for: 30
		description: 'Job didn''t complete in time'.
	self assert: job hasErrors.
	self assert: task hasErrors.
	self assert: task result isNil.
	self assert: task errorDetails errorMessage equals: 'ZeroDivide'.
	remoteRunner stop.
	^ task
]

{ #category : #examples }
GtRrTaskExceptionStrategyExamples >> timeoutReportedOnce [
	"A task that times out is reported once as failed, and not also as done with a nil result.
	The task waits much longer than the timeout, as the timeout is only signalled after the process loop analysis, which can take a few seconds."
	<gtExample>
	<return: #GtRrTaskExceptionStrategyExamples>
	| strategy task taskContext executionContext worker |
	worker := GtRrExamplesMessageRecorder new.
	task := GtRrScriptTask script: '(Delay forSeconds: 30) wait. #completed'.
	taskContext := GtRrTaskContext new task: task.
	strategy := GtRrTaskHeadlessExceptionStrategy new.
	executionContext := (GtRrWorkerExecutionContext new)
				taskContext: taskContext;
				exceptionHandlingStrategy: strategy;
				timeout: 200 milliSeconds;
				worker: worker.
	
	[executionContext forkAndRun.
	self waitForReportsTo: worker]
			ensure: [executionContext stop].
	self assert: worker messages size equals: 1.
	self assert: worker messages first selector equals: #taskFailed:with:.
	self assert: (worker messages first arguments second messageText
				beginsWith: 'Timeout after:')
]

{ #category : #private }
GtRrTaskExceptionStrategyExamples >> waitForReportsTo: aGtRrExamplesMessageRecorder [
	"Wait for the first report to arrive in aGtRrExamplesMessageRecorder, and then a little longer so that a late report, e.g. from the forked #ifCurtailed: notification, also has a chance to arrive.
	The task and its forked notification run at a low priority, so wait with a Delay instead of just yielding.
	A timeout is only reported after the process loop analysis, which can take a few seconds."
	| deadline |
	deadline := DateAndTime now + 10 seconds.
	
	[aGtRrExamplesMessageRecorder messages isEmpty
		and: [DateAndTime now < deadline]]
			whileTrue: [(Delay forMilliseconds: 50) wait].
	(Delay forMilliseconds: 500) wait
]
