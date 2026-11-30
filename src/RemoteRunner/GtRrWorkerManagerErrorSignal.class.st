"
I am emitted by a {{gtClass:GtRrWorkerManager}} when it handles an error instead of letting it suspend the process, and carry the handled exception.
My subclasses tell where the error happened.
"
Class {
	#name : #GtRrWorkerManagerErrorSignal,
	#superclass : #GtRemoteRunnerSignal,
	#instVars : [
		'exception'
	],
	#category : #'RemoteRunner-Signals'
}

{ #category : #serialization }
GtRrWorkerManagerErrorSignal >> asGtJsonLogDictionary [
	"The exception itself isn't serialised, only its description"

	^ super asGtJsonLogDictionary
		at: 'exceptionDescription'
			put: (exception ifNotNil: [ :anException | anException description ]);
		yourself
]

{ #category : #accessing }
GtRrWorkerManagerErrorSignal >> exception [
	"Answer the exception that the worker manager handled"

	^ exception
]

{ #category : #accessing }
GtRrWorkerManagerErrorSignal >> exception: anException [
	exception := anException
]

{ #category : #printing }
GtRrWorkerManagerErrorSignal >> printOneLineContentsOn: aStream [
	super printOneLineContentsOn: aStream.
	aStream
		<< ' | ';
		<< (exception ifNil: [ '' ] ifNotNil: [ :anException | anException description ])
]
