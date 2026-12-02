Class {
	#name : #GtRrExamplesMqServerRecorder,
	#superclass : #Object,
	#instVars : [
		'sentTaskContexts',
		'sentTaskContextsFirst',
		'stoppedWorkerIds'
	],
	#category : #'RemoteRunner-MQ'
}

{ #category : #initialization }
GtRrExamplesMqServerRecorder >> initialize [
	super initialize.
	sentTaskContexts := OrderedCollection new.
	sentTaskContextsFirst := OrderedCollection new.
	stoppedWorkerIds := OrderedCollection new
]

{ #category : #testing }
GtRrExamplesMqServerRecorder >> isRunning [
	"The recorder stands in for a connected GtRrMqServer"
	^true
]

{ #category : #accessing }
GtRrExamplesMqServerRecorder >> newWorkerConnection [
	^GtRrMqWorkerConnection new
]

{ #category : #private }
GtRrExamplesMqServerRecorder >> sendWorkerTaskContext: aWorkerTaskContext [
	sentTaskContexts add: aWorkerTaskContext
]

{ #category : #private }
GtRrExamplesMqServerRecorder >> sendWorkerTaskContextFirst: aWorkerTaskContext [
	sentTaskContextsFirst add: aWorkerTaskContext
]

{ #category : #accessing }
GtRrExamplesMqServerRecorder >> sentTaskContexts [
	"Answer the GtRrWorkerTaskContexts sent to the task queue, in order"
	^sentTaskContexts
]

{ #category : #accessing }
GtRrExamplesMqServerRecorder >> sentTaskContextsFirst [
	"Answer the GtRrWorkerTaskContexts sent to the front of the task queue (retries), in order"
	^sentTaskContextsFirst
]

{ #category : #actions }
GtRrExamplesMqServerRecorder >> stopWorker: aWorkerId [
	"Record the stop instead of sending it to the worker"

	stoppedWorkerIds add: aWorkerId
]

{ #category : #accessing }
GtRrExamplesMqServerRecorder >> stoppedWorkerIds [
	"Answer the ids of the workers the runner asked to stop"

	^ stoppedWorkerIds
]
