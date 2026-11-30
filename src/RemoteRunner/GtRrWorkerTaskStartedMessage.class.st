Class {
	#name : #GtRrWorkerTaskStartedMessage,
	#superclass : #GtRrWorkerMessage,
	#instVars : [
		'taskContextId',
		'taskId',
		'jobId'
	],
	#category : #RemoteRunner
}

{ #category : #'as yet unclassified' }
GtRrWorkerTaskStartedMessage >> jobId [
	^jobId
]

{ #category : #'as yet unclassified' }
GtRrWorkerTaskStartedMessage >> jobId: anObject [
	jobId := anObject
]

{ #category : #'as yet unclassified' }
GtRrWorkerTaskStartedMessage >> processMq: mqMessage processor: aGtRrProcessor for: anOwner [
	"Process the receiver.
	If the task is no longer considered executing or the registered worker can't be found the worker has probably died, don't start the task.
	MQ workers take their tasks from the queue, this is where the runner learns which worker was assigned a task"

	| remoteRunner |
	remoteRunner := anOwner remoteRunner.
	remoteRunner markTaskStarted: taskContextId.
	remoteRunner
		critical: [ remoteRunner currentlyExecutingTasks
				at: taskContextId
				ifPresent: [ :taskContext | 
					remoteRunner registeredWorkers
						at: workerId
						ifPresent: [ :worker | 
							remoteRunner noteWorkerAssignedTask: worker.
							remoteRunner timeoutManager addContext: taskContext.
							taskContext workerConnection: worker ]
						ifAbsent: [  ] ]
				ifAbsent: [  "Ignore if the task has already finished"(remoteRunner
						critical: [ remoteRunner currentlyExecutingJobs
								anySatisfy: [ :job | job results anySatisfy: [ :task | task taskId = taskId ] ] ])
						ifFalse: [ GtRrMqTaskMissingSignal new
								taskContextId: taskContextId;
								taskId: taskId;
								jobId: jobId;
								emit ] ] ]
]

{ #category : #accessing }
GtRrWorkerTaskStartedMessage >> taskContextId [
	^ taskContextId
]

{ #category : #accessing }
GtRrWorkerTaskStartedMessage >> taskContextId: anObject [
	taskContextId := anObject
]

{ #category : #accessing }
GtRrWorkerTaskStartedMessage >> taskId [
	^taskId
]

{ #category : #accessing }
GtRrWorkerTaskStartedMessage >> taskId: anObject [
	taskId := anObject
]
