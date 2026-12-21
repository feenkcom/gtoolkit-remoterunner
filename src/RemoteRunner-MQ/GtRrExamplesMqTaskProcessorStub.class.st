"
I play the GtRrStompMqProcessor and the MQ message of a GtRrMqTaskProcessor in examples, without an MQ server: I record the frames written, and the task I process waits until #releaseTask.
"
Class {
	#name : #GtRrExamplesMqTaskProcessorStub,
	#superclass : #Object,
	#instVars : [
		'taskCallback',
		'started',
		'release',
		'writes'
	],
	#category : #'RemoteRunner-MQ'
}

{ #category : #accessing }
GtRrExamplesMqTaskProcessorStub >> ackFrame [
	"Play the MQ message as well: answer its acknowledgement frame"
	^#ack
]

{ #category : #initialization }
GtRrExamplesMqTaskProcessorStub >> initialize [
	super initialize.
	started := Semaphore new.
	release := Semaphore new.
	writes := OrderedCollection new
]

{ #category : #processing }
GtRrExamplesMqTaskProcessorStub >> processTaskMqMessage: mqMessage gtMessage: gtMessage owner: anOwner [
	"Signal that the task started, then wait until #releaseTask"
	started signal.
	release wait
]

{ #category : #synchronization }
GtRrExamplesMqTaskProcessorStub >> releaseTask [
	release signal
]

{ #category : #accessing }
GtRrExamplesMqTaskProcessorStub >> taskCallback [
	^taskCallback
]

{ #category : #accessing }
GtRrExamplesMqTaskProcessorStub >> taskCallback: aBlock [
	taskCallback := aBlock
]

{ #category : #synchronization }
GtRrExamplesMqTaskProcessorStub >> waitUntilStarted [
	^started waitTimeoutMilliseconds: 5000
]

{ #category : #processing }
GtRrExamplesMqTaskProcessorStub >> write: aStampFrame [
	writes add: aStampFrame
]

{ #category : #accessing }
GtRrExamplesMqTaskProcessorStub >> writes [
	"Answer the frames written to the MQ server, in order"
	^writes
]
