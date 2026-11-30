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
	"Run the task without any general error handling.
	Subclasses will overwrite / define how to handle exceptions.
	If the task execution doesn't complete, fork a process to notify of failure.  The fork is required to work around a bug in unwinding the stack and evaluating ensure: & ifCurtailed: blocks.
	The execution context reports the task only once, so the forked notification is ignored if the task has already been reported, e.g. by the exception handler of a subclass."
	| result |
	
	[
	[[result := taskContext task timedRun] on: GtRrTimeoutTaskError
		do: 
			[:ex |
			self notifyTaskTimedOut: taskContext inContext: aGtRrWorkerExecutionContext].
	aGtRrWorkerExecutionContext reportTaskDone: result]
			on: GtRrWorkerTerminationNotification
			do: [:ex | ]]
			ifCurtailed: 
				[
				[self notifyTaskDidntComplete: taskContext
					inContext: aGtRrWorkerExecutionContext]
						fork]
]
