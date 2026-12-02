"
I am emitted by a {{gtClass:GtRrMutexWatchdog}} when an error ends one of its checks, see {{gtMethod:GtRrMutexWatchdog>>#checkGuardedAt:}}. The watchdog carries on with its next check.
I carry the error's description and stack, as strings.
"
Class {
	#name : #GtRrMutexWatchdogErrorSignal,
	#superclass : #GtRrMutexWatchdogSignal,
	#instVars : [
		'errorDescription',
		'errorStack'
	],
	#category : #'RemoteRunner-Signals'
}

{ #category : #'instance creation' }
GtRrMutexWatchdogErrorSignal class >> fromGtJsonDictionary: aDictionary [
	| signal |
	signal := super fromGtJsonDictionary: aDictionary.
	aDictionary
		at: 'errorDescription'
			ifPresent: [ :aValue | signal errorDescription: aValue ];
		at: 'errorStack' ifPresent: [ :aValue | signal errorStack: aValue ].
	^ signal
]

{ #category : #converting }
GtRrMutexWatchdogErrorSignal >> asGtJsonLogDictionary [
	^ super asGtJsonLogDictionary
		at: 'errorDescription' put: errorDescription;
		at: 'errorStack' put: errorStack;
		yourself
]

{ #category : #accessing }
GtRrMutexWatchdogErrorSignal >> errorDescription [
	"Answer the description of the error that ended a check of the watchdog"

	^ errorDescription
]

{ #category : #accessing }
GtRrMutexWatchdogErrorSignal >> errorDescription: aString [
	errorDescription := aString
]

{ #category : #accessing }
GtRrMutexWatchdogErrorSignal >> errorStack [
	"Answer the stack of the error, as a String, one frame per line"

	^ errorStack
]

{ #category : #accessing }
GtRrMutexWatchdogErrorSignal >> errorStack: aString [
	errorStack := aString
]

{ #category : #initialization }
GtRrMutexWatchdogErrorSignal >> initializeFromTimestamp: aDateAndTime andData: aCollection [
	super initializeFromTimestamp: aDateAndTime andData: aCollection.
	errorDescription := aCollection at: 4
]

{ #category : #printing }
GtRrMutexWatchdogErrorSignal >> printOneLineContentsOn: aStream [
	"The error's stack spans many lines: it is in the JSON log, see #asGtJsonLogDictionary"

	super printOneLineContentsOn: aStream.
	aStream
		<< ' | ';
		<< errorDescription asString
]

{ #category : #printing }
GtRrMutexWatchdogErrorSignal >> signalTypeLabel [
	^ 'Mutex Watchdog Error Signal'
]
