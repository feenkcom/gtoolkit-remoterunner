Class {
	#name : #GtRrExamplesMqServerRecorder,
	#superclass : #Object,
	#instVars : [
		'sentTaskContexts',
		'sentTaskContextsFirst'
	],
	#category : #'RemoteRunner-MQ'
}

{ #category : #initialization }
GtRrExamplesMqServerRecorder >> initialize [
	super initialize.
	sentTaskContexts := OrderedCollection new.
	sentTaskContextsFirst := OrderedCollection new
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
