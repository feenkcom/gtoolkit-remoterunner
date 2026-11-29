Class {
	#name : #GtRrExamplesMqProcessorRecorder,
	#superclass : #Object,
	#instVars : [
		'writes',
		'messages'
	],
	#category : #'RemoteRunner-MQ'
}

{ #category : #accessing }
GtRrExamplesMqProcessorRecorder >> failedMessages [
	^messages select: [:each | each class = GtRrWorkerTaskFailedMessage]
]

{ #category : #initialization }
GtRrExamplesMqProcessorRecorder >> initialize [
	super initialize.
	writes := OrderedCollection new.
	messages := OrderedCollection new
]

{ #category : #accessing }
GtRrExamplesMqProcessorRecorder >> messages [
	"Answer the GtRrMessages sent to the MQ server, in order"
	^messages
]

{ #category : #processing }
GtRrExamplesMqProcessorRecorder >> sendGtMessage: aGtRrMessage to: aGtRrMqQueueDefinition [
	messages add: aGtRrMessage
]

{ #category : #processing }
GtRrExamplesMqProcessorRecorder >> write: aStampFrame [
	writes add: aStampFrame
]

{ #category : #accessing }
GtRrExamplesMqProcessorRecorder >> writes [
	"Answer the frames written to the MQ server, in order"
	^writes
]
