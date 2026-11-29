Class {
	#name : #GtRrTaskNotStartedTimeout,
	#superclass : #GtRrContext,
	#instVars : [
		'taskContext',
		'timeout',
		'timeoutTime'
	],
	#classVars : [
		'NotStartedTimeout'
	],
	#category : #'RemoteRunner-MQ'
}

{ #category : #accessing }
GtRrTaskNotStartedTimeout class >> notStartedTimeout [
	"Answer the Duration a task may wait between being sent to the task queue and being started by a worker.
	The runner can't tell a task waiting in the queue from one that has been lost, so the default is the MQ message time-to-live plus a grace period.
	Note that the deadline uses the value of GtRrStompMqProcessor class>>messageTtl at dispatch time, while the broker applies the x-message-ttl the task queue was declared with.  Changing MessageTtl after the queue exists can make the two diverge."
	<return: #Duration>
	^NotStartedTimeout
		ifNil: [GtRrStompMqProcessor messageTtl milliSeconds + 10 minutes]
]

{ #category : #accessing }
GtRrTaskNotStartedTimeout class >> notStartedTimeout: aDurationOrNil [
	"Set the Duration a task may wait before being started, nil = default"
	NotStartedTimeout := aDurationOrNil
]

{ #category : #'instance creation' }
GtRrTaskNotStartedTimeout class >> taskContext: aGtRrTaskContext dispatchedAt: aDateAndTime [
	| timeout |
	timeout := self notStartedTimeout.
	^self
		taskContext: aGtRrTaskContext
		timeout: timeout
		deadline: aDateAndTime + timeout
]

{ #category : #'instance creation' }
GtRrTaskNotStartedTimeout class >> taskContext: aGtRrTaskContext timeout: aDuration deadline: aDateAndTime [
	^self new
		setTaskContext: aGtRrTaskContext
		timeout: aDuration
		deadline: aDateAndTime
]

{ #category : #accessing }
GtRrTaskNotStartedTimeout >> contextTimeoutTime [
	"Answer the absolute time by which the task must have been started"
	<return: #DateAndTime>
	^timeoutTime
]

{ #category : #accessing }
GtRrTaskNotStartedTimeout >> failureMessage [
	^'Task not started within ' , timeout printString
]

{ #category : #testing }
GtRrTaskNotStartedTimeout >> isFinished [
	"The receiver is no longer required once the task has started, finished or been terminated"
	^taskContext isNotStarted not
]

{ #category : #printing }
GtRrTaskNotStartedTimeout >> printOn: aStream [
	aStream
		<< 'Not started timeout: ';
		print: taskContext
]

{ #category : #accessing }
GtRrTaskNotStartedTimeout >> remoteRunner [
	^taskContext remoteRunner
]

{ #category : #initialization }
GtRrTaskNotStartedTimeout >> setTaskContext: aGtRrTaskContext timeout: aDuration deadline: aDateAndTime [
	taskContext := aGtRrTaskContext.
	timeout := aDuration.
	timeoutTime := aDateAndTime
]

{ #category : #accessing }
GtRrTaskNotStartedTimeout >> taskContext [
	<return: #GtRrTaskContext>
	^taskContext
]

{ #category : #accessing }
GtRrTaskNotStartedTimeout >> timeout [
	<return: #Duration>
	^timeout
]

{ #category : #private }
GtRrTaskNotStartedTimeout >> timeoutContext [
	"Fail the task if it is still waiting to be started.
	The task is terminated through its task context so that the retry policy is applied."
	| remoteRunner |
	remoteRunner := self remoteRunner.
	remoteRunner critical: 
			[remoteRunner currentlyExecutingTasks at: taskContext taskContextId
				ifPresent: 
					[:aTaskContext |
					(aTaskContext == taskContext and: [aTaskContext isNotStarted])
						ifTrue: [aTaskContext terminateTaskBecause: self failureMessage]]]
]
