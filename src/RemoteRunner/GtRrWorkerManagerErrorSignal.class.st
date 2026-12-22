"
I am emitted by a {{gtClass:GtRrWorkerManager}} when it handles an error instead of letting it suspend the process, and carry the handled exception.
My subclasses tell where the error happened.
"
Class {
	#name : #GtRrWorkerManagerErrorSignal,
	#superclass : #GtRemoteRunnerSignal,
	#instVars : [
		'exception',
		'exceptionDescription'
	],
	#category : #'RemoteRunner-Signals'
}

{ #category : #'instance creation' }
GtRrWorkerManagerErrorSignal class >> fromGtJsonDictionary: aDictionary [
	| signal |
	signal := super fromGtJsonDictionary: aDictionary.
	aDictionary
		at: 'processId' ifPresent: [:aValue | signal processId: aValue];
		at: 'exceptionDescription'
			ifPresent: [:aValue | signal exceptionDescription: aValue].
	^signal
]

{ #category : #serialization }
GtRrWorkerManagerErrorSignal >> asGtJsonLogDictionary [
	"The exception itself isn't serialised, only its description"
	^(super asGtJsonLogDictionary)
		at: 'exceptionDescription' put: exceptionDescription;
		yourself
]

{ #category : #accessing }
GtRrWorkerManagerErrorSignal >> exception [
	"Answer the exception that the worker manager handled"

	^ exception
]

{ #category : #accessing }
GtRrWorkerManagerErrorSignal >> exception: anException [
	exception := anException.
	exceptionDescription := anException
				ifNotNil: [:anError | anError description]
]

{ #category : #accessing }
GtRrWorkerManagerErrorSignal >> exceptionDescription [
	"Answer the description of the exception that the worker manager handled, also available once the signal is read back from a JSON log"
	^exceptionDescription
]

{ #category : #accessing }
GtRrWorkerManagerErrorSignal >> exceptionDescription: aString [
	exceptionDescription := aString
]

{ #category : #printing }
GtRrWorkerManagerErrorSignal >> printOneLineContentsOn: aStream [
	"Don't use the pipe-separated format of the superclass: the signal is read back from its JSON log only"
	aStream << self signalTypeLabel.
	exceptionDescription
		ifNotNil: 
			[:aString |
			aStream
				<< ': ';
				<< aString]
]

{ #category : #accessing }
GtRrWorkerManagerErrorSignal >> signalTypeLabel [
	"Answer the label of the receiver's type of signal"
	^'Worker manager error'
]
