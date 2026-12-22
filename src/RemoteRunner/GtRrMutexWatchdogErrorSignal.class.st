"
I am emitted by a {{gtClass:GtRrMutexWatchdog}} when an error ends one of its checks, see {{gtMethod:GtRrMutexWatchdog>>#reportError:}}. The watchdog carries on with its next check.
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
		at: 'processId' ifPresent: [:aValue | signal processId: aValue];
		at: 'errorDescription'
			ifPresent: [:aValue | signal errorDescription: aValue];
		at: 'errorStack' ifPresent: [:aValue | signal errorStack: aValue].
	^signal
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

{ #category : #printing }
GtRrMutexWatchdogErrorSignal >> printOneLineContentsOn: aStream [
	"The error's stack spans many lines: it is in the JSON log, see #asGtJsonLogDictionary.
	Don't use the pipe-separated format of the superclass: the signal is read back from its JSON log only"
	aStream
		<< self signalTypeLabel;
		<< ': ';
		<< monitorName asString.
	errorDescription
		ifNotNil: 
			[:aString |
			aStream
				<< ': ';
				<< aString]
]

{ #category : #printing }
GtRrMutexWatchdogErrorSignal >> signalTypeLabel [
	^ 'Mutex Watchdog Error Signal'
]
