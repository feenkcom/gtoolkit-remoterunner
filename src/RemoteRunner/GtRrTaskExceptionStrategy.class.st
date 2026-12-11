"
GtRrTaskExceptionStrategys define how exceptions, including halt, are handled by the workers.
"
Class {
	#name : #GtRrTaskExceptionStrategy,
	#superclass : #Object,
	#category : #'RemoteRunner-ExceptionHandling'
}

{ #category : #testing }
GtRrTaskExceptionStrategy >> allowDebugger [
	"Answer a boolean indicating whether the debugger should be opened as the result of an exception"

	^ false
]

{ #category : #accessing }
GtRrTaskExceptionStrategy >> notifyTaskDidntComplete: taskContext inContext: aGtRrWorkerExecutionContext [
	"Notify the runner that the task failed to complete for unknown reasons.
	This is ignored if the task has already been reported."
	aGtRrWorkerExecutionContext reportTaskFailed: (Error new
				messageText: 'Task process terminated unexpectedly')
]

{ #category : #accessing }
GtRrTaskExceptionStrategy >> notifyTaskTimedOut: taskContext inContext: aGtRrWorkerExecutionContext [
	aGtRrWorkerExecutionContext
		reportTaskFailed: (Error new messageText: 'Timeout after: '
						, aGtRrWorkerExecutionContext timeout printString)
]

{ #category : #accessing }
GtRrTaskExceptionStrategy >> runTask: taskContext inContext: aGtRrWorkerExecutionContext [
	"Run the task without any general error handling. Subclasses define how to handle exceptions.
	A debugger can unwind a copy of the task stack in another process. Only report curtailment from the original process.
	Fork the notification to work around a bug in unwinding ensure: and ifCurtailed: blocks.
	The execution context ignores the notification if the task has already been reported."

	| result taskProcess |
	taskProcess := Processor activeProcess.
	[ [ result := [ taskContext task timedRun ]
			on: GtRrTimeoutTaskError
			do: [ :ex | self notifyTaskTimedOut: taskContext inContext: aGtRrWorkerExecutionContext ].
	aGtRrWorkerExecutionContext reportTaskDone: result ]
		on: GtRrWorkerTerminationNotification
		do: [ :ex |  ] ]
		ifCurtailed: [ Processor activeProcess == taskProcess
				ifTrue: [ [ self
						notifyTaskDidntComplete: taskContext
						inContext: aGtRrWorkerExecutionContext ] fork ] ]
]
