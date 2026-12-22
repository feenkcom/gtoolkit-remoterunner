"
I am emitted by {{gtMethod:GtRrMqServer>>#stop}} when the broker can't be reached to delete the server's queues; they then expire through x-expires.
"
Class {
	#name : #GtRrMqQueueDeletionFailedSignal,
	#superclass : #GtRemoteRunnerSignal,
	#instVars : [
		'exception',
		'queuePrefix',
		'exceptionDescription'
	],
	#category : #'RemoteRunner-Signals'
}

{ #category : #'instance creation' }
GtRrMqQueueDeletionFailedSignal class >> fromGtJsonDictionary: aDictionary [
	| signal |
	signal := super fromGtJsonDictionary: aDictionary.
	aDictionary
		at: 'processId' ifPresent: [:aValue | signal processId: aValue];
		at: 'queuePrefix' ifPresent: [:aValue | signal queuePrefix: aValue];
		at: 'exceptionDescription'
			ifPresent: [:aValue | signal exceptionDescription: aValue].
	^signal
]

{ #category : #serialization }
GtRrMqQueueDeletionFailedSignal >> asGtJsonLogDictionary [
	"The exception itself isn't serialised, only its description"
	^(super asGtJsonLogDictionary)
		at: 'queuePrefix' put: queuePrefix;
		at: 'exceptionDescription' put: exceptionDescription;
		yourself
]

{ #category : #accessing }
GtRrMqQueueDeletionFailedSignal >> exception [
	"Answer the network error that prevented the queues from being deleted"
	^exception
]

{ #category : #accessing }
GtRrMqQueueDeletionFailedSignal >> exception: anException [
	exception := anException.
	exceptionDescription := anException
				ifNotNil: [:anError | anError description]
]

{ #category : #accessing }
GtRrMqQueueDeletionFailedSignal >> exceptionDescription [
	"Answer the description of the network error, also available once the signal is read back from a JSON log"
	^exceptionDescription
]

{ #category : #accessing }
GtRrMqQueueDeletionFailedSignal >> exceptionDescription: aString [
	exceptionDescription := aString
]

{ #category : #printing }
GtRrMqQueueDeletionFailedSignal >> printOneLineContentsOn: aStream [
	"Don't use the pipe-separated format of the superclass: the signal is read back from its JSON log only"
	aStream
		<< self signalTypeLabel;
		<< ': ';
		<< queuePrefix asString.
	exceptionDescription
		ifNotNil: 
			[:aString |
			aStream
				<< ': ';
				<< aString]
]

{ #category : #accessing }
GtRrMqQueueDeletionFailedSignal >> queuePrefix [
	"Answer the prefix of the queues that could not be deleted"
	^queuePrefix
]

{ #category : #accessing }
GtRrMqQueueDeletionFailedSignal >> queuePrefix: aString [
	queuePrefix := aString
]

{ #category : #accessing }
GtRrMqQueueDeletionFailedSignal >> signalTypeLabel [
	^'MQ Queue Deletion Failed Signal'
]
