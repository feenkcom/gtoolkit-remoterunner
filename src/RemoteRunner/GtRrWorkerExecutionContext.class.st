"
nil
"
Class {
	#name : #GtRrWorkerExecutionContext,
	#superclass : #Object,
	#instVars : [
		'worker',
		'executionProcess',
		'taskContext',
		'timeout',
		'semaphore',
		'timeoutProcess',
		'exceptionHandlingStrategy',
		'isTaskReported',
		'reportMutex'
	],
	#category : #'RemoteRunner-Worker'
}

{ #category : #testing }
GtRrWorkerExecutionContext >> allowDebugger [
	"Answer a boolean indicating whether the debugger should be opened as the result of an exception"
	
	^ self exceptionHandlingStrategy allowDebugger
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> cancelWithReason: aString [
	"Cancel the running task by signalling an error in its process, like #timeoutTask does.
	The task fails with aString as its error message; the worker keeps running.
	Answer a boolean indicating whether a running task was signalled.
	
	Warning: the error is signalled wherever the task is, so it can leave the image in an unknown state. Depending on exactly what the task was doing (e.g. holding a lock, compiling or loading code, writing a file), it can break the worker. If the worker misbehaves afterwards, stop it and start a new one."

	executionProcess ifNil: [ ^ false ].
	(executionProcess isTerminated or: [ executionProcess isTerminating ])
		ifTrue: [ ^ false ].
	executionProcess signalException: (Error new messageText: aString).
	^ true
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> exceptionHandlingStrategy [

	^ exceptionHandlingStrategy ifNil:
		[ taskContext exceptionHandlingStrategy ifNil:
			[ worker exceptionHandlingStrategy ] ]
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> exceptionHandlingStrategy: anObject [

	exceptionHandlingStrategy := anObject
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> forkAndRun [
	"Run the task and timeout monitor in separate processes.  Some UI processes are executed at userBackgroundPriority, so run just under that to avoid slowing down the UI when run in-image.  Dedicated workers shouldn't have higher priority processes anyway."
	executionProcess := GtRrProcessRegistry
				forkAt: Processor userBackgroundPriority - 2
				named: taskContext taskId , ' execution'
				do: [self runTask].
	timeout
		ifNotNil: 
			[timeoutProcess := GtRrProcessRegistry
						forkAt: Processor lowIOPriority
						named: taskContext taskId , ' timeout'
						do: [self timeoutTask]]
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> initialize [
	super initialize.
	semaphore := Semaphore new.
	isTaskReported := false.
	reportMutex := Mutex new
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> reportTaskDone: anObject [
	"Report to the worker that the receiver's task completed with anObject as its result, and signal the task's completion, unless the task has already been reported."
	self reportTaskWith: [worker taskDone: taskContext with: anObject]
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> reportTaskFailed: anError [
	"Report to the worker that the receiver's task failed with anError, and signal the task's completion, unless the task has already been reported."
	self reportTaskWith: [worker taskFailed: taskContext with: anError]
]

{ #category : #private }
GtRrWorkerExecutionContext >> reportTaskWith: aBlock [
	"Evaluate aBlock to report the receiver's task to the worker, and signal the task's completion, unless the task has already been reported.
	The task process and the forked #ifCurtailed: notification can both report the task, so each task is reported at most once (see feenkcom/gtoolkit#5333).
	The report is made under reportMutex: a concurrent report waits until this one has finished, and is then ignored.  The mutex is reentrant and the task is only marked as reported once aBlock has completed, so a report that fails doesn't suppress the report of its failure: with the headless strategy, an error signalled during the report (e.g. the result can't be serialised, or the timeout is signalled) is reported by the strategy's exception handler from the same process; with the other strategies the error escapes the task and the forked #ifCurtailed: notification reports the task as terminated unexpectedly.
	The completion is signalled in an ensure: block, so that an exception signalled between marking the task as reported and signalling the completion can't leave the worker waiting.  If the failure of a report is itself reported, the completion is signalled twice, which is harmless as the semaphore belongs to this task only."
	reportMutex critical: 
			[isTaskReported ifTrue: [^self].
			
			[aBlock value.
			isTaskReported := true]
					ensure: [isTaskReported ifTrue: [self signalTaskCompletion]]]
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> runTask [
	"Run the task with the receiver's environment set up."

	GtRrCurrentWorkerExecutionContext value: self.
	self exceptionHandlingStrategy
		runTask: taskContext
		inContext: self.
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> signalTaskCompletion [

	semaphore signal
]

{ #category : #'start-stop' }
GtRrWorkerExecutionContext >> stop [

	self stopTimeout.
	self stopExecution.
]

{ #category : #'start-stop' }
GtRrWorkerExecutionContext >> stopExecution [
	executionProcess ifNil: [ ^ self ].
	(executionProcess isTerminating or: [ executionProcess isTerminated ])
		ifFalse: [ executionProcess signalException: GtRrWorkerTerminationNotification new ]
]

{ #category : #'start-stop' }
GtRrWorkerExecutionContext >> stopTimeout [
	timeoutProcess ifNil: [ ^ self ].
	(timeoutProcess isTerminating or: [ timeoutProcess isTerminated ])
		ifFalse: [ timeoutProcess terminate ]
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> taskContext [

	^ taskContext
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> taskContext: aTaskContext [

	self assert: taskContext isNil
		description: 'Attempt to replace the taskContext'.

	taskContext := aTaskContext
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> timeout [
	<return: #Duration>

	^ timeout
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> timeout: aDuration [

	timeout := aDuration
]

{ #category : #private }
GtRrWorkerExecutionContext >> timeoutTask [
	| loopAnalysis taskError |

	timeout wait.
	"Don't terminate the process if it is already terminated or is suspended (likely being debugged)"
	(executionProcess isTerminated or: [ executionProcess isSuspended ]) ifTrue: [ ^ self ].
	loopAnalysis := GtProcessLoopAnalyser new
		process: executionProcess;
		run.
	taskError := GtRrTimeoutTaskError new.
	taskError pharoLinkAdditionalData at: #loopAnalysis put: loopAnalysis report.
	taskError initializeProcessesReport.
	executionProcess signalException: taskError.
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> waitForTaskCompletion [

	semaphore wait
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> worker [

	^ worker
]

{ #category : #accessing }
GtRrWorkerExecutionContext >> worker: anObject [

	worker := anObject
]
